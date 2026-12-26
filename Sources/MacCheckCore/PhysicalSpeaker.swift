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
