import Foundation
import CoreFoundation
#if os(macOS)
import Darwin
import IOKit
#endif

/// A snapshot from the battery, independent of an external adapter's power rating.
/// Empty fields indicate missing or unrecognised measurements.
public struct PowerSample: Equatable, Sendable {
    public let percent: Double?
    public let temperatureC: Double?
    public let onAC: Bool?
    public let charging: Bool?
    public let currentMA: Double?
    public let voltageMV: Double?

    public init(percent: Double? = nil, temperatureC: Double? = nil, onAC: Bool? = nil,
                charging: Bool? = nil, currentMA: Double? = nil, voltageMV: Double? = nil) {
        self.percent = percent
        self.temperatureC = temperatureC
        self.onAC = onAC
        self.charging = charging
        self.currentMA = currentMA
        self.voltageMV = voltageMV
    }
}

public enum ProbeEngine {
    /// Call on a worker thread. Subprocesses never launch a shell, use sudo or pass seller input.
    public static func run(_ check: Check, context: RunContext) -> [Finding] {
        guard !context.isCancelled() else { return [] }
        #if os(macOS)
        let probe = LocalProbe(context: context)
        let result: [Finding]
        switch check {
        case .hardware: result = probe.hardware()
        case .battery: result = probe.battery()
        case .storageInfo: result = probe.storage()
        case .thermal: result = probe.thermal()
        case .sensors: result = probe.sensorSample()
        case .reliability: result = probe.reliability()
        case .security: result = probe.security()
        case .connectivity: result = probe.connectivity()
        case .filesystem: result = probe.filesystem()
        default: return []
        }
        if !context.isCancelled() { context.progress(1, check.title) }
        return result
        #else
        return [Finding("probe.\(check.id)", check.area, check.title, "Requires macOS", status: .unsupported)]
        #endif
    }

    /// Safe to poll periodically. No subprocesses, file reads or elevated privileges.
    public static func powerSample() -> PowerSample? {
        #if os(macOS)
        return BatteryProbe.capture().sample
        #else
        return nil
        #endif
    }
}

typealias ProbeMap = [String: Any]

/// Parsers deliberately accept only known fields. No raw stdout, unexpected keys,
/// diagnostic paths or localized error messages are passed into findings.
enum ProbeValue {
    static func map(_ value: Any?) -> ProbeMap { value as? ProbeMap ?? [:] }
    static func rows(_ value: Any?) -> [ProbeMap] { value as? [ProbeMap] ?? [] }

    static func text(_ value: Any?) -> String? {
        guard let raw = value as? String, raw.utf8.count <= 512 else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }

    static func token(_ value: Any?, _ pattern: String) -> String? {
        guard let s = text(value), s.range(of: "^(?:\(pattern))$", options: .regularExpression) == s.startIndex..<s.endIndex
        else { return nil }
        return s
    }

    static func number(_ value: Any?) -> NSNumber? {
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite { return n }
        return nil
    }

    static func int(_ value: Any?, in range: ClosedRange<Int>) -> Int? {
        let raw = number(value)?.stringValue ?? text(value)
        guard let raw, let n = Int(raw), range.contains(n) else { return nil }
        return n
    }

    static func bool(_ value: Any?) -> Bool? {
        if let n = value as? NSNumber, ["0", "1"].contains(n.stringValue) { return n.boolValue }
        switch text(value)?.lowercased() {
        case "yes", "true", "1": return true
        case "no", "false", "0": return false
        default: return nil
        }
    }

    static func capture(_ line: String, _ pattern: String) -> String? {
        guard line.utf8.count <= 512, let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)), match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: line) else { return nil }
        return String(line[range])
    }

    static func decimal(_ value: Double, _ places: Int = 1) -> String {
        String(format: "%.*f", locale: Locale(identifier: "en_US_POSIX"), places, value)
    }

    static func plist(_ data: Data?) -> ProbeMap {
        guard let data else { return [:] }
        return map(try? PropertyListSerialization.propertyList(from: data, format: nil))
    }

    static func json(_ data: Data?) -> ProbeMap {
        guard let data else { return [:] }
        return map(try? JSONSerialization.jsonObject(with: data))
    }
}

#if os(macOS)
struct LocalProbe {
    let context: RunContext

    /// Drain while the child runs. A full pipe must never block a large system report.
    /// Timeout, cancellation, truncation, invalid output and nonzero exit all fail closed.
    func run(_ path: String, _ arguments: [String], seconds: Double = 7, limit: Int = 2_000_000) -> Data? {
        guard !context.isCancelled() else { return nil }
        let task = Process()
        let pipe = Pipe()
        let fd = pipe.fileHandleForReading.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) != -1 else { return nil }
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        task.environment = ["PATH": "/usr/bin:/usr/sbin:/bin:/sbin", "LC_ALL": "C", "LANG": "C"]
        task.standardInput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        task.standardOutput = pipe
        do { try task.run() } catch { return nil }
        try? pipe.fileHandleForWriting.close()
        defer {
            try? pipe.fileHandleForReading.close()
            if task.isRunning {
                task.terminate()
                // An unresponsive utility must not block cancellation or keep a scan alive.
                for _ in 0..<10 where task.isRunning { Thread.sleep(forTimeInterval: 0.02) }
                if task.isRunning { _ = Darwin.kill(task.processIdentifier, SIGKILL) }
            }
        }

        var result = Data()
        var bytes = [UInt8](repeating: 0, count: 16_384)
        let deadline = ProcessInfo.processInfo.systemUptime + seconds
        while ProcessInfo.processInfo.systemUptime < deadline && !context.isCancelled() {
            let readCount = bytes.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if readCount > 0 {
                guard result.count + readCount <= limit else { return nil }
                result.append(contentsOf: bytes.prefix(readCount))
                continue
            }
            if readCount == 0 && !task.isRunning { return task.terminationStatus == 0 ? result : nil }
            if readCount < 0 && errno != EAGAIN && errno != EINTR { return nil }
            Thread.sleep(forTimeInterval: 0.02)
        }
        return nil
    }

    func output(_ path: String, _ arguments: [String], seconds: Double = 7) -> String? {
        guard let data = run(path, arguments, seconds: seconds) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func profile(_ types: [String]) -> ProbeMap {
        ProbeValue.json(run("/usr/sbin/system_profiler", ["-json", "-timeout", "10"] + types, seconds: 14))
    }

    static func registry(_ service: String, keys: [String]) -> ProbeMap {
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(service))
        guard entry != 0 else { return [:] }
        defer { IOObjectRelease(entry) }
        return registryProperties(entry, keys)
    }

    static func registryProperties(_ entry: io_registry_entry_t, _ keys: [String]) -> ProbeMap {
        var values: ProbeMap = [:]
        for key in keys {
            values[key] = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        return values
    }

    static func sysText(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, (1...512).contains(size) else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        let status = bytes.withUnsafeMutableBytes { sysctlbyname(name, $0.baseAddress, &size, nil, 0) }
        return status == 0 ? String(bytes: bytes.prefix { $0 != 0 }, encoding: .utf8) : nil
    }

    static func sysCount(_ name: String) -> Int? {
        var n: Int32 = 0
        var size = MemoryLayout.size(ofValue: n)
        guard sysctlbyname(name, &n, &size, nil, 0) == 0, size == MemoryLayout<Int32>.size,
              (0...4096).contains(n) else { return nil }
        return Int(n)
    }
}
#endif
