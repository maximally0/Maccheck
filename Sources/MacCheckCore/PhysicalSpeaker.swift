import Foundation

/// A one-second, low-level sine sweep in exactly one channel. PCM is generated in memory.
public enum SpeakerChannel: String, CaseIterable {
    case left, right

    public func wave() -> Data {
        let sampleRate = 44_100
        let size = sampleRate * 4
        var result = Data(capacity: size + 44)

        func append(_ value: Int, bytes: Int) {
            for n in 0..<bytes {
                result.append(UInt8(truncatingIfNeeded: value >> (8 * n)))
            }
        }

        result.append(contentsOf: "RIFF".utf8)
        append(size + 36, bytes: 4)
        result.append(contentsOf: "WAVEfmt ".utf8)
        append(16, bytes: 4)
        append(1, bytes: 2) // linear PCM
        append(2, bytes: 2) // stereo
        append(sampleRate, bytes: 4)
        append(sampleRate * 4, bytes: 4)
        append(4, bytes: 2)
        append(16, bytes: 2)
        result.append(contentsOf: "data".utf8)
        append(size, bytes: 4)

        for frame in 0..<sampleRate {
            let t = Double(frame) / Double(sampleRate)
            let phase = 2 * Double.pi * (230 * t + 985 * t * t)
            let fade = min(1, 25 * t, 25 * (1 - t))
            let signal = Int(4_800 * fade * sin(phase))
            append(self == .left ? signal : 0, bytes: 2)
            append(self == .right ? signal : 0, bytes: 2)
        }
        return result
    }
}

/// Converts one short, native little-endian PCM buffer into display activity.
/// No sample storage. The meter spans −65 dBFS to 0 dBFS and is not calibrated for SPL.
public enum MicrophoneMeter {
    public enum Encoding {
        case signed16, signed24, signed32, float32
        public var width: Int {
            switch self {
            case .signed16: return 2
            case .signed24: return 3
            case .signed32, .float32: return 4
            }
        }
    }

    public static func level(decibels: Double) -> Double? {
        if decibels == -.infinity { return 0 }
        guard decibels.isFinite else { return nil }
        return min(1, max(0, (decibels + 65) / 65))
    }

    public static func level(_ bytes: UnsafeRawBufferPointer, encoding: Encoding) -> Double? {
        let width = encoding.width
        guard !bytes.isEmpty, bytes.count % width == 0 else { return nil }
        let count = min(bytes.count / width, 2_048)
        var squares = 0.0
        for i in 0..<count {
            let index = i * width
            let value: Double
            switch encoding {
            case .signed16:
                value = Double(bytes.loadUnaligned(fromByteOffset: index, as: Int16.self)) / 32_768
            case .signed24:
                let high = Int(Int8(bitPattern: bytes[index + 2])) << 16
                value = Double(high | (Int(bytes[index + 1]) << 8) | Int(bytes[index])) / 8_388_608
            case .signed32:
                value = Double(bytes.loadUnaligned(fromByteOffset: index, as: Int32.self)) / 2_147_483_648
            case .float32:
                value = Double(bytes.loadUnaligned(fromByteOffset: index, as: Float.self))
            }
            squares += value * value
        }
        guard squares > 0 else { return squares == 0 ? 0 : nil }
        return level(decibels: 10 * log10(squares / Double(count)))
    }
}
