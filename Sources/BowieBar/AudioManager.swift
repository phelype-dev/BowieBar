import Foundation
import CoreAudio

final class AudioManager {
    private var devicesListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultInputListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultOutputListenerBlock: AudioObjectPropertyListenerBlock?

    private var onAudioChange: (() -> Void)?

    func startObserving(onChange: @escaping () -> Void) {
        stopObserving()
        self.onAudioChange = onChange

        let systemObject = AudioObjectID(kAudioObjectSystemObject)
        let queue = DispatchQueue.main

        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let devBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.onAudioChange?()
        }
        if AudioObjectAddPropertyListenerBlock(systemObject, &devicesAddr, queue, devBlock) == noErr {
            devicesListenerBlock = devBlock
        }

        var inputAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let inBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.onAudioChange?()
        }
        if AudioObjectAddPropertyListenerBlock(systemObject, &inputAddr, queue, inBlock) == noErr {
            defaultInputListenerBlock = inBlock
        }

        var outputAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let outBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.onAudioChange?()
        }
        if AudioObjectAddPropertyListenerBlock(systemObject, &outputAddr, queue, outBlock) == noErr {
            defaultOutputListenerBlock = outBlock
        }
    }

    func stopObserving() {
        let systemObject = AudioObjectID(kAudioObjectSystemObject)
        let queue = DispatchQueue.main

        if let block = devicesListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(systemObject, &addr, queue, block)
            devicesListenerBlock = nil
        }

        if let block = defaultInputListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultInputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(systemObject, &addr, queue, block)
            defaultInputListenerBlock = nil
        }

        if let block = defaultOutputListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(systemObject, &addr, queue, block)
            defaultOutputListenerBlock = nil
        }

        onAudioChange = nil
    }

    deinit {
        stopObserving()
    }

    func allDevices() -> [AudioDeviceInfo] {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize) == noErr,
              dataSize > 0
        else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return []
        }

        return deviceIDs.compactMap { deviceID in
            guard let name = getStringProperty(deviceID: deviceID, selector: kAudioDevicePropertyDeviceNameCFString),
                  let uid = getStringProperty(deviceID: deviceID, selector: kAudioDevicePropertyDeviceUID)
            else {
                return nil
            }

            let hasOutput = channelCount(deviceID: deviceID, scope: kAudioDevicePropertyScopeOutput) > 0
            let hasInput = channelCount(deviceID: deviceID, scope: kAudioDevicePropertyScopeInput) > 0
            let transport = getTransportType(deviceID: deviceID)
            let isBT = transport == kAudioDeviceTransportTypeBluetooth ||
                       transport == kAudioDeviceTransportTypeBluetoothLE
            let isBuiltIn = transport == kAudioDeviceTransportTypeBuiltIn
            let sampleRate = getSampleRate(deviceID: deviceID)

            return AudioDeviceInfo(
                id: deviceID,
                uid: uid,
                name: name,
                hasInput: hasInput,
                hasOutput: hasOutput,
                isBluetooth: isBT,
                isBuiltIn: isBuiltIn,
                sampleRate: sampleRate
            )
        }
    }

    func outputDevices() -> [AudioDeviceInfo] {
        allDevices().filter { $0.hasOutput }
    }

    func inputDevices() -> [AudioDeviceInfo] {
        allDevices().filter { $0.hasInput }
    }

    func defaultOutputDeviceID() -> AudioDeviceID? {
        getDefaultDeviceID(selector: kAudioHardwarePropertyDefaultOutputDevice)
    }

    func defaultInputDeviceID() -> AudioDeviceID? {
        getDefaultDeviceID(selector: kAudioHardwarePropertyDefaultInputDevice)
    }

    @discardableResult
    func setDefaultOutput(deviceID: AudioDeviceID) -> Bool {
        let ok1 = setDefaultDevice(deviceID: deviceID, selector: kAudioHardwarePropertyDefaultOutputDevice)
        _ = setDefaultDevice(deviceID: deviceID, selector: kAudioHardwarePropertyDefaultSystemOutputDevice)
        return ok1
    }

    @discardableResult
    func setDefaultInput(deviceID: AudioDeviceID) -> Bool {
        setDefaultDevice(deviceID: deviceID, selector: kAudioHardwarePropertyDefaultInputDevice)
    }

    func isDeviceRunningSomewhere(deviceID: AudioDeviceID) -> Bool {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &propAddress, 0, nil, &size, &running)
        return status == noErr && running != 0
    }

    func findOutputDevice(matchingName name: String, bluetoothAddress: String? = nil) -> AudioDeviceInfo? {
        let outputs = outputDevices()
        if let addr = bluetoothAddress?.lowercased().replacingOccurrences(of: ":", with: "-") {
            if let byUID = outputs.first(where: { $0.uid.lowercased().contains(addr) }) {
                return byUID
            }
        }
        let lower = name.lowercased()
        return outputs.first(where: { $0.name.lowercased() == lower })
            ?? outputs.first(where: { $0.name.lowercased().contains(lower) })
    }

    func findInputDevice(matchingName name: String, bluetoothAddress: String? = nil) -> AudioDeviceInfo? {
        let inputs = inputDevices()
        if let addr = bluetoothAddress?.lowercased().replacingOccurrences(of: ":", with: "-") {
            if let byUID = inputs.first(where: { $0.uid.lowercased().contains(addr) }) {
                return byUID
            }
        }
        let lower = name.lowercased()
        return inputs.first(where: { $0.name.lowercased() == lower })
            ?? inputs.first(where: { $0.name.lowercased().contains(lower) })
    }

    func findBuiltInOutput() -> AudioDeviceInfo? {
        outputDevices().first(where: { $0.isBuiltIn })
    }

    func findBuiltInInput() -> AudioDeviceInfo? {
        inputDevices().first(where: { $0.isBuiltIn })
    }

    // MARK: - Private CoreAudio Helpers

    private func getDefaultDeviceID(selector: AudioObjectPropertySelector) -> AudioDeviceID? {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &size, &deviceID)
        return status == noErr && deviceID != 0 ? deviceID : nil
    }

    private func setDefaultDevice(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> Bool {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var mutableID = deviceID
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, size, &mutableID)
        return status == noErr
    }

    private func getStringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(deviceID, &propAddress, 0, nil, &size, &cfStr)
        guard status == noErr, let str = cfStr?.takeRetainedValue() else {
            return nil
        }
        return str as String
    }

    private func getTransportType(deviceID: AudioDeviceID) -> UInt32 {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        _ = AudioObjectGetPropertyData(deviceID, &propAddress, 0, nil, &size, &transport)
        return transport
    }

    private func getSampleRate(deviceID: AudioDeviceID) -> Double {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        _ = AudioObjectGetPropertyData(deviceID, &propAddress, 0, nil, &size, &rate)
        return rate
    }

    private func channelCount(deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> Int {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &propAddress, 0, nil, &dataSize) == noErr,
              dataSize > 0
        else {
            return 0
        }

        let bufferListPtr = UnsafeMutableRawPointer.allocate(byteCount: Int(dataSize), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { bufferListPtr.deallocate() }

        guard AudioObjectGetPropertyData(deviceID, &propAddress, 0, nil, &dataSize, bufferListPtr) == noErr else {
            return 0
        }

        let audioBufferList = UnsafeMutableAudioBufferListPointer(bufferListPtr.assumingMemoryBound(to: AudioBufferList.self))
        return audioBufferList.reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}
