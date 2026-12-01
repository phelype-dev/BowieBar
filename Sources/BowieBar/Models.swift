import Foundation
import Carbon

struct PairedBluetoothDevice: Identifiable, Equatable, Hashable {
    let address: String // normalized lowercase hyphenated, e.g. "41-aa-00-8d-2c-0a"
    let name: String
    let isConnected: Bool
    let isAudioDevice: Bool

    var id: String { address }

    var formattedAddress: String {
        address.replacingOccurrences(of: "-", with: ":").uppercased()
    }
}

struct AudioDeviceInfo: Identifiable, Equatable, Hashable {
    let id: UInt32 // AudioDeviceID
    let uid: String
    let name: String
    let hasInput: Bool
    let hasOutput: Bool
    let isBluetooth: Bool
    let isBuiltIn: Bool
    let sampleRate: Double
}

enum RemoteDeviceKind: String, CaseIterable, Identifiable, Codable {
    case iphone = "iphone"
    case otherMac = "other_mac"
    case windows = "windows"
    case android = "android"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .iphone: return "iPhone"
        case .otherMac: return "Outro Mac"
        case .windows: return "Windows"
        case .android: return "Android"
        }
    }

    var symbolName: String {
        switch self {
        case .iphone: return "iphone"
        case .otherMac: return "laptopcomputer"
        case .windows: return "pc"
        case .android: return "smartphone"
        }
    }

    var shortHint: String {
        switch self {
        case .iphone:
            return "Vaga liberada! Toque áudio ou conecte pelo Centro de Controle do iPhone."
        case .otherMac:
            return "Vaga liberada! Conecte no outro Mac (ou configure um comando de handoff em Ajustes)."
        case .windows:
            return "Vaga liberada! Conecte no Windows (Win+K) ou configure um comando de handoff em Ajustes."
        case .android:
            return "Vaga liberada! Conecte pelo painel Bluetooth ou toque áudio no Android."
        }
    }
}

enum HotKeyPreset: String, CaseIterable, Identifiable, Codable {
    case ctrlOptB = "ctrl_opt_b"
    case cmdShiftOptB = "cmd_shift_opt_b"
    case ctrlShiftB = "ctrl_shift_b"
    case disabled = "disabled"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ctrlOptB: return "⌃⌥B"
        case .cmdShiftOptB: return "⌘⇧⌥B"
        case .ctrlShiftB: return "⌃⇧B"
        case .disabled: return "Desativado"
        }
    }

    var keyCode: UInt32 {
        UInt32(kVK_ANSI_B)
    }

    var carbonModifiers: UInt32 {
        switch self {
        case .ctrlOptB:
            return UInt32(controlKey | optionKey)
        case .cmdShiftOptB:
            return UInt32(cmdKey | shiftKey | optionKey)
        case .ctrlShiftB:
            return UInt32(controlKey | shiftKey)
        case .disabled:
            return 0
        }
    }
}

enum IdleReleaseOption: Int, CaseIterable, Identifiable {
    case off = 0
    case fiveMinutes = 5
    case tenMinutes = 10
    case fifteenMinutes = 15
    case thirtyMinutes = 30

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Desativado"
        case .fiveMinutes: return "5 min sem áudio"
        case .tenMinutes: return "10 min sem áudio"
        case .fifteenMinutes: return "15 min sem áudio"
        case .thirtyMinutes: return "30 min sem áudio"
        }
    }
}

enum ConnectionTransition: Equatable {
    case idle
    case connecting
    case disconnecting
}

struct BatteryStatus: Equatable {
    let percentage: Int
    let isCharging: Bool
}

enum PopoverTab: String, CaseIterable, Identifiable {
    case control = "Controle"
    case settings = "Ajustes"

    var id: String { rawValue }
}

// MARK: - Universal Baseus Audio DSP Modes (BLE GATT BA/AA & 789C)

enum BaseusANCMode: UInt8, CaseIterable, Identifiable {
    case off = 0x00
    case anc = 0x01
    case transparency = 0x02

    var id: UInt8 { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Normal"
        case .anc: return "ANC"
        case .transparency: return "Transpar."
        }
    }

    var symbolName: String {
        switch self {
        case .off: return "ear"
        case .anc: return "ear.badge.checkmark"
        case .transparency: return "waveform.and.person.filled"
        }
    }
}

enum SpatialAudioMode: UInt8, CaseIterable, Identifiable {
    case normal = 0x00
    case music = 0x01
    case cinema = 0x02
    case game = 0x03

    var id: UInt8 { rawValue }

    var displayName: String {
        switch self {
        case .normal: return "Normal"
        case .music: return "Música"
        case .cinema: return "Cinema"
        case .game: return "Jogo"
        }
    }

    var symbolName: String {
        switch self {
        case .normal: return "speaker.wave.2"
        case .music: return "music.note"
        case .cinema: return "film"
        case .game: return "gamecontroller"
        }
    }
}

struct EQFilterBand {
    let frequency: UInt16
    let gain: Double      // dB (-12.0 ... +12.0), encoded as UInt16(gain * 10 + 120)
    let qValue: Double    // encoded as UInt16(qValue * 10)
    let filterType: UInt16 // 0 = low shelf, 1 = peaking, 2 = high shelf
}

enum BowieEQPreset: UInt8, CaseIterable, Identifiable {
    case classic = 0x00
    case deepBass = 0x01
    case voice = 0x02
    case hifiLive = 0x03
    case pop = 0x04
    case rock = 0x05
    case jazz = 0x07
    case classical = 0x08
    case trebleBoost = 0x09
    case acoustic = 0x0A

    var id: UInt8 { rawValue }

    var displayName: String {
        switch self {
        case .classic: return "Baseus Clássico"
        case .deepBass: return "Graves Profundos"
        case .voice: return "Voz Clara"
        case .hifiLive: return "Hi-Fi Live"
        case .pop: return "Pop"
        case .rock: return "Rock"
        case .jazz: return "Jazz"
        case .classical: return "Clássica"
        case .trebleBoost: return "Agudos"
        case .acoustic: return "Acústico"
        }
    }

    /// 6-band parametric EQ filters encoded in Baseus's 8-byte LE16 format.
    var filters: [EQFilterBand] {
        switch self {
        case .classic:
            return [
                EQFilterBand(frequency: 100, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 300, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1000, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 3000, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 6000, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 0.0, qValue: 1.0, filterType: 1)
            ]
        case .deepBass:
            return [
                EQFilterBand(frequency: 80, gain: 5.5, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 160, gain: 3.5, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 500, gain: -1.5, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1500, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 4000, gain: 1.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 9000, gain: 2.0, qValue: 0.8, filterType: 2)
            ]
        case .voice:
            return [
                EQFilterBand(frequency: 100, gain: -3.5, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 300, gain: -1.5, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1000, gain: 3.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 2800, gain: 4.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 5500, gain: 2.0, qValue: 1.4, filterType: 1),
                EQFilterBand(frequency: 10000, gain: -1.0, qValue: 0.8, filterType: 2)
            ]
        case .hifiLive:
            return [
                EQFilterBand(frequency: 100, gain: 2.0, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 350, gain: -2.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1200, gain: 1.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 3200, gain: 3.0, qValue: 1.4, filterType: 1),
                EQFilterBand(frequency: 6500, gain: 3.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 4.0, qValue: 0.8, filterType: 2)
            ]
        case .pop:
            return [
                EQFilterBand(frequency: 100, gain: 2.5, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 300, gain: 1.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1000, gain: 2.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 3000, gain: 2.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 6000, gain: 1.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 2.0, qValue: 0.8, filterType: 2)
            ]
        case .rock:
            return [
                EQFilterBand(frequency: 90, gain: 4.5, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 250, gain: 2.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 800, gain: -2.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 2500, gain: 2.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 5500, gain: 4.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 3.5, qValue: 0.8, filterType: 2)
            ]
        case .jazz:
            return [
                EQFilterBand(frequency: 100, gain: 2.0, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 300, gain: 1.5, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1000, gain: -1.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 2800, gain: 2.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 6000, gain: 2.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 1.5, qValue: 0.8, filterType: 2)
            ]
        case .classical:
            return [
                EQFilterBand(frequency: 100, gain: 1.5, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 350, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1000, gain: -1.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 3000, gain: 1.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 6500, gain: 3.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 3.5, qValue: 0.8, filterType: 2)
            ]
        case .trebleBoost:
            return [
                EQFilterBand(frequency: 100, gain: -1.0, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 400, gain: 0.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1500, gain: 1.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 4000, gain: 3.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 7000, gain: 5.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 5.5, qValue: 0.8, filterType: 2)
            ]
        case .acoustic:
            return [
                EQFilterBand(frequency: 100, gain: 1.5, qValue: 0.8, filterType: 0),
                EQFilterBand(frequency: 300, gain: 2.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 1000, gain: 1.0, qValue: 1.0, filterType: 1),
                EQFilterBand(frequency: 3000, gain: 2.5, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 6000, gain: 2.0, qValue: 1.2, filterType: 1),
                EQFilterBand(frequency: 10000, gain: 1.5, qValue: 0.8, filterType: 2)
            ]
        }
    }
}

struct BaseusCapabilities: Equatable {
    var anc: Bool = false
    var spatial: Bool = false
    var eq: Bool = false
    var lowLatency: Bool = false
    var bassBoost: Bool = false
    var windNoise: Bool = false
    var inEar: Bool = false
    var multipointToggle: Bool = false
    var caseBattery: Bool = false

    var hasAnyAudioControl: Bool {
        anc || spatial || eq || lowLatency || bassBoost || windNoise || inEar || multipointToggle
    }
}

struct BowieBLEState: Equatable {
    var isConnected: Bool = false
    var isConnecting: Bool = false
    var connectedDeviceName: String? = nil
    var framing: BaseusFraming = .unknown
    var capabilities: BaseusCapabilities = BaseusCapabilities()

    // Live Hardware States
    var ancMode: BaseusANCMode = .off
    var ancParameter: UInt8 = 0x68
    var spatialMode: SpatialAudioMode = .normal
    var lowLatencyEnabled: Bool = false
    var eqPreset: BowieEQPreset = .classic
    var rawEqIndex: UInt8 = 0
    var bassBoostEnabled: Bool = false
    var windNoiseEnabled: Bool = false
    var inEarEnabled: Bool = false
    var multipointEnabled: Bool = false

    // Battery & Info
    var batteryPercent: Int? = nil
    var leftBattery: Int? = nil
    var rightBattery: Int? = nil
    var caseBattery: Int? = nil
    var caseCharging: Bool = false
    var firmwareVersion: String? = nil
}
