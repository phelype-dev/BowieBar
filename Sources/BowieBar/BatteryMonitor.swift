import Foundation
import IOKit.ps

final class BatteryMonitor {
    private var runLoopSource: CFRunLoopSource?
    private var onChange: (() -> Void)?

    func start(onChange: @escaping () -> Void) {
        stop()
        self.onChange = onChange

        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async {
                monitor.onChange?()
            }
        }

        if let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            self.runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = nil
        }
        onChange = nil
    }

    deinit {
        stop()
    }

    func readBattery(matchingDeviceName targetName: String, address: String? = nil) -> BatteryStatus? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else {
            return nil
        }

        let normalizedTarget = targetName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedAddr = address?.lowercased().replacingOccurrences(of: ":", with: "-")

        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }

            let name = (desc[kIOPSNameKey] as? String ?? "").lowercased()
            let transport = (desc[kIOPSTransportTypeKey] as? String ?? "").lowercased()
            let hwSerial = (desc[kIOPSHardwareSerialNumberKey] as? String ?? "")
                .lowercased()
                .replacingOccurrences(of: ":", with: "-")

            let nameMatches = !normalizedTarget.isEmpty && (name.contains(normalizedTarget) || normalizedTarget.contains(name)) && !name.isEmpty
            let addrMatches = normalizedAddr != nil && !hwSerial.isEmpty && hwSerial == normalizedAddr

            if (nameMatches || addrMatches) && (transport.isEmpty || transport.contains("bluetooth") || !name.contains("internalbattery")) {
                if let current = desc[kIOPSCurrentCapacityKey] as? Int {
                    let isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
                    return BatteryStatus(percentage: max(0, min(100, current)), isCharging: isCharging)
                }
            }
        }

        return nil
    }
}
