import Foundation
import CoreBluetooth

final class BowieBLEManager: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    // Shared Baseus BLE GATT UUIDs across BA/AA & 789C families
    static let advertisedServiceUUID = CBUUID(string: "EDFEC62E-9910-0BAC-5241-D8BDA6932A2E")
    static let serviceUUID = CBUUID(string: "53527AA4-29F7-AE11-4E74-997334782568")
    static let writeCharUUID = CBUUID(string: "EE684B1A-1E9B-ED3E-EE55-F894667E92AC")
    static let notifyCharUUID = CBUUID(string: "654B749C-E37F-AE1F-EBAB-40CA133E3690")

    private static let savedPeripheralMapKey = "bowiebar.ble.peripheralMap"

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?

    private var activeClassicAddress: String = ""
    private var activeClassicName: String = ""
    private var shouldStayConnected: Bool = false

    private var pendingWrites: [Data] = []
    private var isDrainingWrites: Bool = false
    private var scanTimeoutWorkItem: DispatchWorkItem?
    private var framingProbeWorkItem: DispatchWorkItem?
    private var didQueryCapabilities: Bool = false

    private(set) var state = BowieBLEState()
    var onStateUpdate: ((BowieBLEState) -> Void)?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Public Control

    func connectIfPossible(forAddress classicAddress: String, deviceName: String) {
        let switchedTarget = !activeClassicAddress.isEmpty && activeClassicAddress != classicAddress
        activeClassicAddress = classicAddress
        activeClassicName = deviceName
        shouldStayConnected = true

        if switchedTarget {
            resetConnectionState(keepShouldStayConnected: true)
        }

        guard central.state == .poweredOn else { return }

        if state.isConnected || state.isConnecting {
            if state.isConnected {
                queryAllStates()
            }
            return
        }

        state.isConnecting = true
        emitState()

        // Try cached peripheral UUID for this specific Classic BT address first
        if let savedID = savedPeripheralUUID(for: classicAddress),
           let uuid = UUID(uuidString: savedID),
           let known = central.retrievePeripherals(withIdentifiers: [uuid]).first {
            attachAndConnect(known)
            return
        }

        startScanning()
    }

    func disconnect() {
        resetConnectionState(keepShouldStayConnected: false)
    }

    func queryAllStates() {
        guard state.isConnected else { return }
        let framing = state.framing == .unknown ? .bareAABA : state.framing
        enqueueBare([0xBA, 0x02], framing: framing) // Battery L/R
        enqueueBare([0xBA, 0x27], framing: framing) // Case battery (TWS)
        enqueueBare([0xBA, 0x33], framing: framing) // ANC / Transparency
        enqueueBare([0xBA, 0x42], framing: framing) // Spatial Audio (BISA)
        enqueueBare([0xBA, 0x30], framing: framing) // EQ preset
        enqueueBare([0xBA, 0x23], framing: framing) // Low Latency / Game Mode
        enqueueBare([0xBA, 0x53], framing: framing) // Bass Boost
        enqueueBare([0xBA, 0x51], framing: framing) // Wind Noise Reduction
        enqueueBare([0xBA, 0x25], framing: framing) // In-Ear Detection
        enqueueBare([0xBA, 0x57], framing: framing) // Multipoint switch
        if state.firmwareVersion == nil {
            enqueueBare([0xBA, 0x19], framing: framing) // Firmware version
        }
        didQueryCapabilities = true
    }

    func setANCMode(_ mode: BaseusANCMode) {
        guard state.isConnected else { return }
        state.ancMode = mode
        emitState()

        let param: UInt8
        switch mode {
        case .off: param = 0xFF
        case .anc: param = (state.ancParameter == 0 || state.ancParameter == 0xFF) ? 0x68 : state.ancParameter
        case .transparency: param = 0xFF
        }
        enqueueBare([0xBA, 0x34, mode.rawValue, param])
        enqueueBare([0xBA, 0x33])
    }

    func setSpatialMode(_ mode: SpatialAudioMode) {
        guard state.isConnected else { return }
        state.spatialMode = mode
        emitState()
        enqueueBare([0xBA, 0x43, mode.rawValue])
        enqueueBare([0xBA, 0x42])
    }

    func setLowLatency(_ enabled: Bool) {
        guard state.isConnected else { return }
        state.lowLatencyEnabled = enabled
        emitState()
        enqueueBare([0xBA, 0x24, enabled ? 0x01 : 0x00])
        enqueueBare([0xBA, 0x23])
    }

    func setBassBoost(_ enabled: Bool) {
        guard state.isConnected else { return }
        state.bassBoostEnabled = enabled
        emitState()
        if state.framing == .wrapped789c {
            enqueueBare([0xBA, 0x54, enabled ? 0x01 : 0x00, enabled ? 0x02 : 0x00])
        } else {
            enqueueBare([0xBA, 0x54, enabled ? 0x01 : 0x00])
        }
        enqueueBare([0xBA, 0x53])
    }

    func setWindNoise(_ enabled: Bool) {
        guard state.isConnected else { return }
        state.windNoiseEnabled = enabled
        emitState()
        enqueueBare([0xBA, 0x52, enabled ? 0x01 : 0x00])
        enqueueBare([0xBA, 0x51])
    }

    func setInEar(_ enabled: Bool) {
        guard state.isConnected else { return }
        state.inEarEnabled = enabled
        emitState()
        enqueueBare([0xBA, 0x26, enabled ? 0x01 : 0x00])
        enqueueBare([0xBA, 0x25])
    }

    func setMultipoint(_ enabled: Bool) {
        guard state.isConnected else { return }
        state.multipointEnabled = enabled
        emitState()
        enqueueBare([0xBA, 0x58, enabled ? 0x01 : 0x00])
        enqueueBare([0xBA, 0x57])
    }

    func setEQPreset(_ preset: BowieEQPreset) {
        guard state.isConnected else { return }
        state.eqPreset = preset
        state.rawEqIndex = preset.rawValue
        emitState()

        var packet: [UInt8] = [0xBA, 0x31, preset.rawValue]
        for band in preset.filters {
            let freq = band.frequency
            let gainRaw = UInt16(max(0, min(240, Int((band.gain * 10.0 + 120.0).rounded()))))
            let qRaw = UInt16(max(1, min(100, Int((band.qValue * 10.0).rounded()))))
            let fType = band.filterType

            packet.append(UInt8(freq & 0xFF))
            packet.append(UInt8((freq >> 8) & 0xFF))
            packet.append(UInt8(gainRaw & 0xFF))
            packet.append(UInt8((gainRaw >> 8) & 0xFF))
            packet.append(UInt8(qRaw & 0xFF))
            packet.append(UInt8((qRaw >> 8) & 0xFF))
            packet.append(UInt8(fType & 0xFF))
            packet.append(UInt8((fType >> 8) & 0xFF))
        }

        enqueueBare(packet)
        enqueueBare([0xBA, 0x30])
    }

    // MARK: - Private Connection & Framing Auto-Detection

    private func resetConnectionState(keepShouldStayConnected: Bool) {
        shouldStayConnected = keepShouldStayConnected
        scanTimeoutWorkItem?.cancel()
        scanTimeoutWorkItem = nil
        framingProbeWorkItem?.cancel()
        framingProbeWorkItem = nil
        central.stopScan()
        pendingWrites.removeAll()
        isDrainingWrites = false
        didQueryCapabilities = false

        if let p = peripheral {
            central.cancelPeripheralConnection(p)
        }
        peripheral = nil
        writeChar = nil
        notifyChar = nil

        state = BowieBLEState()
        emitState()
    }

    private func startScanning() {
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])

        scanTimeoutWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.central.stopScan()
            if !self.state.isConnected {
                self.state.isConnecting = false
                self.emitState()
            }
        }
        scanTimeoutWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: item)
    }

    private func attachAndConnect(_ p: CBPeripheral) {
        scanTimeoutWorkItem?.cancel()
        scanTimeoutWorkItem = nil
        central.stopScan()

        peripheral = p
        p.delegate = self
        central.connect(p, options: nil)

        let fallback = DispatchWorkItem { [weak self] in
            guard let self, self.shouldStayConnected, !self.state.isConnected else { return }
            if let old = self.peripheral {
                self.central.cancelPeripheralConnection(old)
            }
            self.startScanning()
        }
        scanTimeoutWorkItem = fallback
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: fallback)
    }

    private func startFramingProbe() {
        framingProbeWorkItem?.cancel()
        // Wait 0.6s for unsolicited AA or 789C frames; if none arrive, probe bare BA02, then 789C BA02
        let step1 = DispatchWorkItem { [weak self] in
            guard let self, self.state.isConnected, self.state.framing == .unknown else { return }
            self.enqueueBare([0xBA, 0x02], framing: .bareAABA)

            let step2 = DispatchWorkItem { [weak self] in
                guard let self, self.state.isConnected, self.state.framing == .unknown else { return }
                self.enqueueBare([0xBA, 0x02], framing: .wrapped789c)

                let step3 = DispatchWorkItem { [weak self] in
                    guard let self, self.state.isConnected, !self.didQueryCapabilities else { return }
                    self.queryAllStates()
                }
                self.framingProbeWorkItem = step3
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: step3)
            }
            self.framingProbeWorkItem = step2
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: step2)
        }
        framingProbeWorkItem = step1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: step1)
    }

    private func enqueueBare(_ bareBA: [UInt8], framing overrideFraming: BaseusFraming? = nil) {
        let activeFraming = overrideFraming ?? (state.framing == .unknown ? .bareAABA : state.framing)
        let wire = BaseusProtocol.encodeCommand(bareBA, framing: activeFraming)
        pendingWrites.append(Data(wire))
        drainWritesIfNeeded()
    }

    private func drainWritesIfNeeded() {
        guard !isDrainingWrites, !pendingWrites.isEmpty else { return }
        guard let p = peripheral, let wc = writeChar, p.state == .connected else { return }

        isDrainingWrites = true
        let next = pendingWrites.removeFirst()
        let writeType: CBCharacteristicWriteType = wc.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(next, for: wc, type: writeType)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self else { return }
            self.isDrainingWrites = false
            self.drainWritesIfNeeded()
        }
    }

    private func emitState() {
        onStateUpdate?(state)
    }

    private func savedPeripheralUUID(for classicAddress: String) -> String? {
        let map = UserDefaults.standard.dictionary(forKey: Self.savedPeripheralMapKey) as? [String: String]
        return map?[classicAddress]
    }

    private func savePeripheralUUID(_ uuid: String, for classicAddress: String) {
        guard !classicAddress.isEmpty else { return }
        var map = (UserDefaults.standard.dictionary(forKey: Self.savedPeripheralMapKey) as? [String: String]) ?? [:]
        map[classicAddress] = uuid
        UserDefaults.standard.set(map, forKey: Self.savedPeripheralMapKey)
    }

    private func blePeripheralMatchesActiveTarget(bleName: String, advServices: [CBUUID]) -> Bool {
        let lowerBLE = bleName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerClassic = activeClassicName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let hasBaseusService = advServices.contains(Self.advertisedServiceUUID) || advServices.contains(Self.serviceUUID)

        // Direct substring match with currently selected Classic BT name (e.g. "Baseus Bowie D05" <-> "Bowie D05")
        if !lowerBLE.isEmpty && !lowerClassic.isEmpty {
            let strippedClassic = lowerClassic.replacingOccurrences(of: "baseus ", with: "")
            let strippedBLE = lowerBLE.replacingOccurrences(of: "baseus ", with: "")
            if lowerClassic.contains(lowerBLE) || lowerBLE.contains(strippedClassic) || strippedClassic.contains(strippedBLE) {
                return true
            }
        }

        // Otherwise match any Baseus GATT advertisement or Baseus device name if target looks like a Baseus device
        if BaseusProtocol.looksLikeBaseusDevice(name: activeClassicName) {
            return hasBaseusService || BaseusProtocol.looksLikeBaseusDevice(name: lowerBLE)
        }

        // Even if the classic name was renamed by the user, still match exact Baseus GATT UUID
        return hasBaseusService
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn && shouldStayConnected && !state.isConnected && !activeClassicAddress.isEmpty {
            connectIfPossible(forAddress: activeClassicAddress, deviceName: activeClassicName)
        } else if central.state != .poweredOn {
            state.isConnected = false
            state.isConnecting = false
            emitState()
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        let advServices = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []

        if blePeripheralMatchesActiveTarget(bleName: name, advServices: advServices) {
            savePeripheralUUID(peripheral.identifier.uuidString, for: activeClassicAddress)
            attachAndConnect(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        scanTimeoutWorkItem?.cancel()
        scanTimeoutWorkItem = nil
        savePeripheralUUID(peripheral.identifier.uuidString, for: activeClassicAddress)
        state.connectedDeviceName = peripheral.name ?? activeClassicName
        peripheral.discoverServices([Self.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        state.isConnected = false
        state.isConnecting = false
        emitState()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        writeChar = nil
        notifyChar = nil
        pendingWrites.removeAll()
        isDrainingWrites = false
        didQueryCapabilities = false
        state.isConnected = false
        state.isConnecting = false
        emitState()
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil else { return }
        guard let svc = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
            // Not a Baseus control peripheral
            resetConnectionState(keepShouldStayConnected: false)
            return
        }
        peripheral.discoverCharacteristics([Self.writeCharUUID, Self.notifyCharUUID], for: svc)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil else { return }
        for ch in service.characteristics ?? [] {
            if ch.uuid == Self.writeCharUUID {
                writeChar = ch
            } else if ch.uuid == Self.notifyCharUUID {
                notifyChar = ch
                peripheral.setNotifyValue(true, for: ch)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.uuid == Self.notifyCharUUID, characteristic.isNotifying else { return }
        state.isConnected = true
        state.isConnecting = false
        emitState()
        startFramingProbe()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        let rawBytes = [UInt8](data)
        let unwrapped = BaseusProtocol.unwrapNotify(rawBytes)

        if unwrapped.framing != .unknown && state.framing == .unknown {
            state.framing = unwrapped.framing
            framingProbeWorkItem?.cancel()
            framingProbeWorkItem = nil
            if !didQueryCapabilities {
                queryAllStates()
            }
        }

        var changed = false
        for frame in unwrapped.frames {
            if applyAAFrame(frame) {
                changed = true
            }
        }

        if changed {
            emitState()
        }
    }

    // MARK: - Universal AA Frame Decoder

    private func applyAAFrame(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 3, bytes[0] == 0xAA else { return false }
        let cmd = bytes[1]
        let payload = Array(bytes.dropFirst(2))

        switch cmd {
        case 0x02:
            // AA 02 <L%> 00 <R%> 01
            if payload.count >= 4, payload[1] == 0x00, payload[3] == 0x01 {
                let left = Int(payload[0] & 0x7F)
                let right = Int(payload[2] & 0x7F)
                if left <= 100 && right <= 100 {
                    state.leftBattery = left
                    state.rightBattery = right
                    state.batteryPercent = (left > 0 && right > 0) ? min(left, right) : max(left, right)
                    return true
                }
            } else if let first = payload.first {
                let pct = Int(first & 0x7F)
                if pct <= 100 {
                    state.batteryPercent = pct
                    return true
                }
            }
            return false

        case 0x27:
            // AA 27 <case%> [charging]
            if let raw = payload.first {
                let pct = Int(raw & 0x7F)
                if pct <= 100 {
                    state.capabilities.caseBattery = true
                    state.caseBattery = pct
                    state.caseCharging = (payload.count > 1 && payload[1] != 0) || (raw & 0x80 != 0)
                    return true
                }
            }
            return false

        case 0x33:
            // AA 33 <mode: 00 off | 01 anc | 02 transparency> [param]
            if let modeByte = payload.first, let mode = BaseusANCMode(rawValue: modeByte) {
                state.capabilities.anc = true
                state.ancMode = mode
                if mode == .anc, payload.count >= 2, payload[1] != 0xFF {
                    state.ancParameter = payload[1]
                }
                return true
            }
            return false

        case 0x42:
            // AA 42 <spatialMode: 00..03> [retained]
            if let modeByte = payload.first, let mode = SpatialAudioMode(rawValue: modeByte) {
                state.capabilities.spatial = true
                state.spatialMode = mode
                return true
            }
            return false

        case 0x30:
            // AA 30 <eqIndex>
            if let idx = payload.first {
                state.capabilities.eq = true
                state.rawEqIndex = idx
                if let preset = BowieEQPreset(rawValue: idx) {
                    state.eqPreset = preset
                }
                return true
            }
            return false

        case 0x23:
            // AA 23 <00|01> (Low Latency / Game Mode)
            if let flag = payload.first, flag <= 1 {
                state.capabilities.lowLatency = true
                state.lowLatencyEnabled = (flag == 1)
                return true
            }
            return false

        case 0x53:
            // AA 53 <00|01> [level] (Bass Boost)
            if let flag = payload.first, flag <= 1 {
                state.capabilities.bassBoost = true
                state.bassBoostEnabled = (flag == 1)
                return true
            }
            return false

        case 0x51:
            // AA 51 [..] <00|01> (Wind Noise Reduction)
            if let flag = payload.last, flag <= 1 {
                state.capabilities.windNoise = true
                state.windNoiseEnabled = (flag == 1)
                return true
            }
            return false

        case 0x25:
            // AA 25 <00|01> (In-Ear Detection)
            if let flag = payload.first, flag <= 1 {
                state.capabilities.inEar = true
                state.inEarEnabled = (flag == 1)
                return true
            }
            return false

        case 0x57:
            // AA 57 [..] <00|01> (Multipoint Dual-Connection toggle)
            if let flag = payload.last, flag <= 1 {
                state.capabilities.multipointToggle = true
                state.multipointEnabled = (flag == 1)
                return true
            }
            return false

        case 0x19:
            // AA 19 01 <hi> <lo> ... e.g. 30 07 -> 3.0.7
            if payload.count >= 3 {
                let major = (payload[1] >> 4) & 0x0F
                let minor = payload[1] & 0x0F
                let patch = payload[2]
                state.firmwareVersion = "\(major).\(minor).\(patch)"
                return true
            }
            return false

        default:
            return false
        }
    }
}
