import Foundation

enum BaseusFraming: String, Equatable {
    case unknown
    case bareAABA
    case wrapped789c

    var badgeLabel: String {
        switch self {
        case .unknown: return "BLE"
        case .bareAABA: return "BLE · BA/AA"
        case .wrapped789c: return "BLE · 789C"
        }
    }
}

/// Implements both Baseus BLE framing protocols:
/// 1. Bare `BA`/`AA` (Bowie D05, Bass BP1 Pro, Bowie MC1, H1/M2s family)
/// 2. Wrapped `789C` + custom CRC-16 (Bass BP1 Ultra & newer models)
enum BaseusProtocol {
    static let crcTable: [UInt16] = [
        0x0000, 0xC1C0, 0x81C1, 0x4001, 0x01C3, 0xC003, 0x8002, 0x41C2,
        0x01C6, 0xC006, 0x8007, 0x41C7, 0x0005, 0xC1C5, 0x81C4, 0x4004,
        0x01CC, 0xC00C, 0x800D, 0x41CD, 0x000F, 0xC1CF, 0x81CE, 0x400E,
        0x000A, 0xC1CA, 0x81CB, 0x400B, 0x01C9, 0xC009, 0x8008, 0x41C8,
        0x01D8, 0xC018, 0x8019, 0x41D9, 0x001B, 0xC1DB, 0x81DA, 0x401A,
        0x001E, 0xC1DE, 0x81DF, 0x401F, 0x01DD, 0xC01D, 0x801C, 0x41DC,
        0x0014, 0xC1D4, 0x81D5, 0x4015, 0x01D7, 0xC017, 0x8016, 0x41D6,
        0x01D2, 0xC012, 0x8013, 0x41D3, 0x0011, 0xC1D1, 0x81D0, 0x4010,
        0x01F0, 0xC030, 0x8031, 0x41F1, 0x0033, 0xC1F3, 0x81F2, 0x4032,
        0x0036, 0xC1F6, 0x81F7, 0x4037, 0x01F5, 0xC035, 0x8034, 0x41F4,
        0x003C, 0xC1FC, 0x81FD, 0x403D, 0x01FF, 0xC03F, 0x803E, 0x41FE,
        0x01FA, 0xC03A, 0x803B, 0x41FB, 0x0039, 0xC1F9, 0x81F8, 0x4038,
        0x0028, 0xC1E8, 0x81E9, 0x4029, 0x01EB, 0xC02B, 0x802A, 0x41EA,
        0x01EE, 0xC02E, 0x802F, 0x41EF, 0x002D, 0xC1ED, 0x81EC, 0x402C,
        0x01E4, 0xC024, 0x8025, 0x41E5, 0x0027, 0xC1E7, 0x81E6, 0x4026,
        0x0022, 0xC1E2, 0x81E3, 0x4023, 0x01E1, 0xC021, 0x8020, 0x41E0,
        0x01A0, 0xC060, 0x8061, 0x41A1, 0x0063, 0xC1A3, 0x81A2, 0x4062,
        0x0066, 0xC1A6, 0x81A7, 0x4067, 0x01A5, 0xC065, 0x8064, 0x41A4,
        0x006C, 0xC1AC, 0x81AD, 0x406D, 0x01AF, 0xC06F, 0x806E, 0x41AE,
        0x01AA, 0xC06A, 0x806B, 0x41AB, 0x0069, 0xC1A9, 0x81A8, 0x4068,
        0x0078, 0xC1B8, 0x81B9, 0x4079, 0x01BB, 0xC07B, 0x807A, 0x41BA,
        0x01BE, 0xC07E, 0x807F, 0x41BF, 0x007D, 0xC1BD, 0x81BC, 0x407C,
        0x01B4, 0xC074, 0x8075, 0x41B5, 0x0077, 0xC1B7, 0x81B6, 0x4076,
        0x0072, 0xC1B2, 0x81B3, 0x4073, 0x01B1, 0xC071, 0x8070, 0x41B0,
        0x0050, 0xC190, 0x8191, 0x4051, 0x0193, 0xC053, 0x8052, 0x4192,
        0x0196, 0xC056, 0x8057, 0x4197, 0x0055, 0xC195, 0x8194, 0x4054,
        0x019C, 0xC05C, 0x805D, 0x419D, 0x005F, 0xC19F, 0x819E, 0x405E,
        0x005A, 0xC19A, 0x819B, 0x405B, 0x0199, 0xC059, 0x8058, 0x4198,
        0x0188, 0xC048, 0x8049, 0x4189, 0x004B, 0xC18B, 0x818A, 0x404A,
        0x004E, 0xC18E, 0x818F, 0x404F, 0x018D, 0xC04D, 0x804C, 0x418C,
        0x0044, 0xC184, 0x8185, 0x4045, 0x0187, 0xC047, 0x8046, 0x4186,
        0x0182, 0xC042, 0x8043, 0x4183, 0x0041, 0xC181, 0x8180, 0x4040
    ]

    static func crc16(_ data: [UInt8]) -> UInt16 {
        var acc: UInt32 = 0xFFFF
        for b in data {
            let idx = Int((UInt32(b) ^ acc) & 0xFF)
            let tableVal = UInt32(crcTable[idx])
            acc = ((acc ^ tableVal) >> 8) &+ ((tableVal & 0xFF) << 8)
        }
        return UInt16(acc & 0xFFFF)
    }

    static func opcodeType(_ opcode: UInt8) -> UInt8 {
        switch opcode {
        // type 03 — set / action
        case 0x10, 0x1A, 0x22, 0x24, 0x26, 0x2B, 0x2D, 0x2E, 0x31, 0x34, 0x37, 0x39,
             0x3C, 0x3D, 0x43, 0x45, 0x47, 0x4A, 0x4C, 0x4F, 0x50, 0x52, 0x54, 0x56,
             0x58, 0x5C, 0x5E, 0x5F, 0x60, 0x63, 0x6B, 0x6D, 0x72, 0x75, 0x79, 0x7B,
             0x7D, 0x7F, 0x8D, 0x8F, 0x92, 0x94, 0x97, 0x9B, 0xA2, 0xA4, 0xFE:
            return 0x03
        // type 01 — query / state
        case 0x01, 0x02, 0x12, 0x19, 0x1C, 0x21, 0x23, 0x25, 0x27, 0x2A, 0x2C, 0x2F,
             0x30, 0x33, 0x35, 0x36, 0x38, 0x3A, 0x3B, 0x3E, 0x3F, 0x40, 0x42, 0x44,
             0x46, 0x48, 0x49, 0x4B, 0x4E, 0x51, 0x53, 0x55, 0x57, 0x59, 0x5A, 0x5B,
             0x5D, 0x6A, 0x6C, 0x70, 0x71, 0x74, 0x78, 0x7A, 0x7C, 0x7E, 0x80, 0x8A,
             0x8B, 0x8C, 0x8E, 0x91, 0x93, 0x96, 0x9A, 0xA1, 0xA3:
            return 0x01
        default:
            return 0x00
        }
    }

    static func encodeCommand(_ bareBA: [UInt8], framing: BaseusFraming) -> [UInt8] {
        switch framing {
        case .wrapped789c:
            return wrap789c(bareBA) ?? bareBA
        case .bareAABA, .unknown:
            return bareBA
        }
    }

    static func wrap789c(_ bare: [UInt8]) -> [UInt8]? {
        guard bare.count >= 2, bare[0] == 0xBA else { return nil }
        let opcode = bare[1]
        let ty = opcodeType(opcode)
        var sub = Array(bare.dropFirst(1))

        var body: [UInt8] = [0x78, 0x9C]
        if ty == 0x00 {
            let len = UInt16(sub.count + 7)
            body.append(UInt8((len >> 8) & 0xFF))
            body.append(UInt8(len & 0xFF))
            body.append(0x02)
            body.append(contentsOf: sub)
        } else {
            if opcode == 0x01 {
                sub = [0xFF]
            }
            let length = UInt16(sub.count)
            let lenField = length + 9
            body.append(UInt8((lenField >> 8) & 0xFF))
            body.append(UInt8(lenField & 0xFF))
            body.append(0x02)
            body.append(ty)
            body.append(UInt8(length & 0xFF))
            body.append(contentsOf: sub)
        }

        let crc = crc16(body)
        body.append(UInt8((crc >> 8) & 0xFF))
        body.append(UInt8(crc & 0xFF))
        return body
    }

    /// Unwraps either bare `AA` or CRC-validated `789C` notification frames into bare `AA` frames.
    static func unwrapNotify(_ data: [UInt8]) -> (framing: BaseusFraming, frames: [[UInt8]]) {
        if data.count >= 2, data[0] == 0xAA {
            return (.bareAABA, [data])
        }

        guard data.count >= 6, data[0] == 0x78, data[1] == 0x9C else {
            return (.unknown, [])
        }

        var out: [[UInt8]] = []
        var i = 0
        while i + 6 <= data.count {
            guard data[i] == 0x78, data[i + 1] == 0x9C else { break }
            let total = (Int(data[i + 2]) << 8) | Int(data[i + 3])
            guard total >= 6, i + total <= data.count else { break }

            let pkt = Array(data[i..<(i + total)])
            let body = Array(pkt[0..<(total - 2)])
            let crcRx = (UInt16(pkt[total - 2]) << 8) | UInt16(pkt[total - 1])
            if crc16(body) == crcRx, total > 7 {
                extract789cInner(pkt, into: &out)
            }
            i += total
        }

        return (.wrapped789c, out)
    }

    private static func extract789cInner(_ pkt: [UInt8], into out: inout [[UInt8]]) {
        guard pkt.count >= 8 else { return }
        let code = pkt[5]
        let endExclCrc = pkt.count - 2

        if code == 0x1B || code == 0x4D {
            var frame: [UInt8] = [0xAA]
            frame.append(contentsOf: pkt[5..<endExclCrc])
            if frame.count >= 2 { out.append(frame) }
            return
        }

        var idx = 5
        while idx + 1 < endExclCrc {
            let len = Int(pkt[idx + 1])
            let start = idx + 2
            let stop = start + len
            guard stop <= endExclCrc else { break }
            if len > 0 {
                var frame: [UInt8] = [0xAA]
                frame.append(contentsOf: pkt[start..<stop])
                out.append(frame)
            }
            idx += len + 1
        }
    }

    static func looksLikeBaseusDevice(name: String) -> Bool {
        let lower = name.lowercased()
        let keywords = [
            "baseus", "bowie", "bp1", "aequr", "encok", "eli ", "inspire",
            "storm 1", "simu", "d05", "h1i", "h1s", "h1 pro", "m2s", "ma10",
            "ma20", "mc1", "mc2", "e10", "e12", "e13", "ez10", "bh1", "bc1", "bd1"
        ]
        return keywords.contains(where: { lower.contains($0) })
    }
}
