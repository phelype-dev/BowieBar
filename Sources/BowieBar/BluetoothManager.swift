import Foundation
import IOBluetooth

final class BluetoothManager: NSObject {
    private let btQueue = DispatchQueue(label: "com.phelype.bowiebar.bluetooth", qos: .userInitiated)
    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotification: IOBluetoothUserNotification?
    private var onStateChange: (() -> Void)?

    static let defaultBowieAddress = "41-aa-00-8d-2c-0a"

    func startObserving(onStateChange: @escaping () -> Void) {
        stopObserving()
        self.onStateChange = onStateChange

        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(handleDeviceConnected(_:device:))
        )
    }

    func stopObserving() {
        connectNotification?.unregister()
        connectNotification = nil
        disconnectNotification?.unregister()
        disconnectNotification = nil
        onStateChange = nil
    }

    deinit {
        stopObserving()
    }

    func registerDisconnectObserver(forAddress address: String) {
        disconnectNotification?.unregister()
        disconnectNotification = nil

        if let device = findIOBluetoothDevice(address: address), device.isConnected() {
            disconnectNotification = device.register(
                forDisconnectNotification: self,
                selector: #selector(handleDeviceDisconnected(_:device:))
            )
        }
    }

    @objc private func handleDeviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        DispatchQueue.main.async { [weak self] in
            self?.onStateChange?()
        }
    }

    @objc private func handleDeviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        DispatchQueue.main.async { [weak self] in
            self?.onStateChange?()
        }
    }

    func pairedDevices() -> [PairedBluetoothDevice] {
        guard let raw = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return []
        }

        var byAddress: [String: PairedBluetoothDevice] = [:]

        for dev in raw {
            guard let rawAddr = dev.addressString, !rawAddr.isEmpty else { continue }
            let addr = normalizeAddress(rawAddr)
            let name = dev.name ?? addr.uppercased()
            let connected = dev.isConnected()
            // Major class 4 = Audio/Video, or headset/handsfree flags, or name hints
            let isAudio = dev.deviceClassMajor == 4 ||
                dev.isHandsFreeDevice ||
                name.lowercased().contains("bowie") ||
                name.lowercased().contains("baseus") ||
                name.lowercased().contains("airpod") ||
                name.lowercased().contains("head") ||
                name.lowercased().contains("buds") ||
                name.lowercased().contains("fone")

            let item = PairedBluetoothDevice(
                address: addr,
                name: name,
                isConnected: connected,
                isAudioDevice: isAudio
            )

            if let existing = byAddress[addr] {
                if item.isConnected && !existing.isConnected {
                    byAddress[addr] = item
                }
            } else {
                byAddress[addr] = item
            }
        }

        return byAddress.values.sorted { lhs, rhs in
            if lhs.address == Self.defaultBowieAddress { return true }
            if rhs.address == Self.defaultBowieAddress { return false }
            if lhs.isAudioDevice != rhs.isAudioDevice { return lhs.isAudioDevice }
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func isConnected(address: String) -> Bool {
        findIOBluetoothDevice(address: address)?.isConnected() ?? false
    }

    func connect(address: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let normalized = normalizeAddress(address)
        btQueue.async { [weak self] in
            guard let self, let device = self.findIOBluetoothDevice(address: normalized) else {
                DispatchQueue.main.async {
                    completion(.failure(BluetoothError.deviceNotFound))
                }
                return
            }

            if device.isConnected() {
                DispatchQueue.main.async {
                    completion(.success(()))
                }
                return
            }

            // 8000 baseband slots ~= 5.0 seconds page timeout
            let status = device.openConnection(nil, withPageTimeout: 8000, authenticationRequired: false)
            DispatchQueue.main.async {
                if status == kIOReturnSuccess || device.isConnected() {
                    self.registerDisconnectObserver(forAddress: normalized)
                    completion(.success(()))
                } else {
                    completion(.failure(BluetoothError.connectionFailed(status)))
                }
            }
        }
    }

    func disconnect(address: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let normalized = normalizeAddress(address)
        btQueue.async { [weak self] in
            guard let self, let device = self.findIOBluetoothDevice(address: normalized) else {
                DispatchQueue.main.async {
                    completion(.failure(BluetoothError.deviceNotFound))
                }
                return
            }

            if !device.isConnected() {
                DispatchQueue.main.async {
                    completion(.success(()))
                }
                return
            }

            let status = device.closeConnection()
            DispatchQueue.main.async {
                if status == kIOReturnSuccess || !device.isConnected() {
                    completion(.success(()))
                } else {
                    completion(.failure(BluetoothError.disconnectionFailed(status)))
                }
            }
        }
    }

    func disconnectSynchronouslyIfNeeded(address: String) {
        let normalized = normalizeAddress(address)
        if let device = findIOBluetoothDevice(address: normalized), device.isConnected() {
            _ = device.closeConnection()
        }
    }

    private func findIOBluetoothDevice(address: String) -> IOBluetoothDevice? {
        let target = normalizeAddress(address)
        if let raw = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
            if let match = raw.first(where: {
                if let a = $0.addressString {
                    return normalizeAddress(a) == target
                }
                return false
            }) {
                return match
            }
        }
        return IOBluetoothDevice(addressString: target)
    }

    private func normalizeAddress(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: ":", with: "-")
    }
}

enum BluetoothError: LocalizedError {
    case deviceNotFound
    case connectionFailed(IOReturn)
    case disconnectionFailed(IOReturn)

    var errorDescription: String? {
        switch self {
        case .deviceNotFound:
            return "Fone não encontrado nos dispositivos pareados."
        case .connectionFailed(let code):
            return "Não foi possível conectar (código \(code)). Verifique se o fone está ligado ou se já está com os 2 slots Multipoint ocupados."
        case .disconnectionFailed(let code):
            return "Falha ao desconectar (código \(code))."
        }
    }
}
