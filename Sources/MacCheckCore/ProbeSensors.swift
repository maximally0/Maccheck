import Foundation
#if os(macOS)
import IOKit
#endif

/// Read-only subset of Stats' MIT-licensed SMC packet layout and sensor map.
/// No arbitrary keys, selector parameters, key enumeration or control operations.
/// The driver protocol and channel assignments are undocumented by Apple.
enum SensorChannel: String {
    case TC0D, TC0P, TCGC, TG0D
    case Tp01, Tp09, Tp1h, Te05, Tf04, Tp00, Tp0O, Tp0j, Tp0m, Tp05
    case Tg05, Tg0D, Tg0f, Tg0j, Tf14, Tf18, Tg0K, Tg0L, Tg0U, Tg0X, Tg1e, Tg0d
    case FNum, F0Ac, F1Ac

    static let packetLength = 80

    /// Four-character codes in the 64-bit macOS ABI are native little-endian
    /// UInt32 values. Use explicit offsets to avoid Swift struct layout assumptions.
    var metadataRequest: [UInt8] {
        var request = [UInt8](repeating: 0, count: Self.packetLength)
        request.replaceSubrange(0..<4, with: rawValue.utf8.reversed())
        request[42] = 9 // read key information
        return request
    }

    private func valid(_ packet: [UInt8]) -> Bool {
        packet.count == Self.packetLength && packet[40] == 0 && packet[41] == 0
    }

    private enum Encoding { case count, rpm, celsius, float }

    private func encoding(_ metadata: [UInt8]) -> Encoding? {
        guard valid(metadata), metadata[29...31].allSatisfy({ $0 == 0 }) else { return nil }
        let type = String(decoding: metadata[32...35].reversed(), as: UTF8.self)
        let length = metadata[28]
        switch self {
        case .FNum: return length == 1 && type == "ui8 " ? .count : nil
        case .F0Ac, .F1Ac:
            if length == 2 && type == "fpe2" { return .rpm }
        default:
            if length == 2 && type == "sp78" { return .celsius }
        }
        return length == 4 && type == "flt " ? .float : nil
    }

    func valueRequest(for metadata: [UInt8]) -> [UInt8]? {
        guard encoding(metadata) != nil else { return nil }
        var request = metadataRequest
        request[28] = metadata[28] // whitelisted 1, 2 or 4 bytes
        request[42] = 5 // read bytes
        return request
    }

    func decode(metadata: [UInt8], response: [UInt8]) -> Double? {
        guard valid(response), let format = encoding(metadata) else { return nil }
        let word = (UInt16(response[48]) << 8) | UInt16(response[49])
        let value: Double
        switch format {
        case .count: value = Double(response[48])
        case .celsius: value = Double(Int16(bitPattern: word)) / 256
        case .rpm: value = Double(word) / 4
        case .float:
            let bits = response[48...51].reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            value = Double(Float(bitPattern: bits))
        }
        return accepts(value) ? value : nil
    }

    func accepts(_ value: Double) -> Bool {
        guard value.isFinite else { return false }
        switch self {
        case .FNum: return (0...2).contains(value) && value.rounded() == value
        case .F0Ac, .F1Ac: return (0...15_000).contains(value)
        default: return (1...125).contains(value)
        }
    }
}

struct ExtraSensorProbe {
    let cpu: [SensorChannel]
    let gpu: [SensorChannel]
    let activeCooling: Bool
    static let source = "IOKit · AppleSMC (optional)"

    /// Only enable a map if the kernel's chip and notebook identifier agree.
    init?(model: String?, chip: String?) {
        guard let model, let chip, let family = MacBookCatalog.family(model),
              let cooling = MacBookCatalog.cooling(model) else { return nil }
        if family == "Intel" {
            guard chip.hasPrefix("Intel(R) ") || chip.hasPrefix("Intel ") else { return nil }
        } else {
            guard FactorySpec.lookup(model)?.options.contains(where: { $0.chip == chip }) == true else { return nil }
        }
        activeCooling = cooling == "Active"
        switch family {
        case "Intel": (cpu, gpu) = ([.TC0D, .TC0P], [.TCGC, .TG0D])
        case "M1": (cpu, gpu) = ([.Tp01, .Tp09], [.Tg05, .Tg0D])
        case "M2": (cpu, gpu) = ([.Tp01, .Tp1h], [.Tg0f, .Tg0j])
        case "M3": (cpu, gpu) = ([.Te05, .Tf04], [.Tf14, .Tf18])
        case "M4": (cpu, gpu) = ([.Te05, .Tp01], [.Tg0K, .Tg0L])
        case "M5": (cpu, gpu) = ([.Tp00, .Tp0O], [.Tg0U, .Tg0X])
        case "M6": (cpu, gpu) = ([.Tp0j, .Tp0m], [.Tg1e, .Tg0d])
        case "A18": (cpu, gpu) = ([.Te05, .Tp05], [.Tg05, .Tg0D])
        default: return nil
        }
    }

    static func unavailable(_ explanation: String) -> [Finding] {
        [Finding("thermal.smc", .thermal, "Additional temperature and fan readings", "Unavailable",
                 status: .unsupported, detail: explanation, source: source, confidence: .low)]
    }

    func findings(read: (SensorChannel) -> Double?) -> [Finding] {
        func value(_ channel: SensorChannel) -> Double? {
            guard let reading = read(channel), channel.accepts(reading) else { return nil }
            return reading
        }
        var rows = [Finding]()
        for (group, channels) in [("CPU", cpu), ("GPU", gpu)] {
            let readings = channels.compactMap(value)
            let peak = readings.max()
            let stop = (peak ?? 0) >= 105
            let details = stop ? "A selected channel reached the 105 °C inspection cutoff. Let the Mac cool and retest." :
                "Highest of \(readings.count) available readings from two selected channels. Their physical locations vary and may include nearby sensors."
            rows.append(Finding("thermal.smc.\(group.lowercased())", .thermal, "\(group) sensor estimate",
                                peak.map { "\(ProbeValue.decimal($0)) °C" } ?? "Not exposed",
                                status: peak == nil ? .unsupported : stop ? .warning : .info,
                                detail: peak == nil ? "No usable reading. Refer to macOS thermal pressure." : details,
                                source: Self.source, confidence: .low, critical: stop, samples: readings))
        }
        if activeCooling {
            var fans = [Double]()
            if let count = value(.FNum) {
                if count >= 1, let first = value(.F0Ac) { fans.append(first) }
                if count == 2, let second = value(.F1Ac) { fans.append(second) }
            }
            let rpm = fans.map { ProbeValue.decimal($0, 0) }.joined(separator: ", ")
            rows.append(Finding("thermal.smc.fans", .thermal, "Fan speed estimate", fans.isEmpty ? "Not exposed" : "\(rpm) rpm",
                                status: fans.isEmpty ? .unsupported : .info,
                                detail: "Fans may stop at idle. Zero or absent telemetry alone cannot establish a fault.",
                                source: Self.source, confidence: .low, samples: fans))
        }
        return rows
    }

    /// Only initial findings from this optional probe can enable resampling.
    static func canRepeat(_ prior: [Finding]) -> Bool {
        guard !ScanPlan.shouldStop(after: prior) else { return false }
        return prior.contains { row in
            guard row.area == .thermal, row.source == source, row.status == .info, !row.sensitive else { return false }
            switch row.id {
            case "thermal.smc.cpu", "thermal.smc.gpu": return row.samples.contains { (1..<105).contains($0) }
            case "thermal.smc.fans": return row.samples.contains { (0...15_000).contains($0) }
            default: return false
            }
        }
    }
}

/// Throttle across workload boundaries, including the first read of each test.
final class SensorReadGate: @unchecked Sendable {
    private let lock = NSLock()
    private var last: Double?

    func claim(at now: Double) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard now.isFinite, last.map({ now - $0 >= 5 }) ?? true else { return false }
        last = now
        return true
    }
}

#if os(macOS)
private let sensorReadGate = SensorReadGate()

extension LocalProbe {
    func sensorSample() -> [Finding] { sensorSample(repeating: false) }

    func repeatSensorSample() -> [Finding] {
        guard !context.isCancelled(), ExtraSensorProbe.canRepeat(context.prior) else { return [] }
        return sensorSample(repeating: true)
    }

    private func sensorSample(repeating: Bool) -> [Finding] {
        guard !context.isCancelled() else { return [] }
        if !repeating { context.progress(0.1, "Identifying supported sensor channels") }
        guard Self.sysCount("kern.hv_vmm_present") != 1,
              let probe = ExtraSensorProbe(model: Self.sysText("hw.model"), chip: Self.sysText("machdep.cpu.brand_string")) else {
            return ExtraSensorProbe.unavailable("No verified channel map for this combination of model and processor.")
        }
        let start = ProcessInfo.processInfo.systemUptime
        guard sensorReadGate.claim(at: start) else {
            return repeating ? [] : ExtraSensorProbe.unavailable("The previous sample was less than five seconds ago.")
        }
        if !repeating { context.progress(0.4, "Reading optional temperature and fan channels") }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return ExtraSensorProbe.unavailable("No controller was exposed.") }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS, connection != 0 else {
            return ExtraSensorProbe.unavailable("macOS did not allow a controller connection. No extra access was requested.")
        }
        defer { IOServiceClose(connection) }

        func query(_ channel: SensorChannel, metadata: [UInt8]? = nil) -> [UInt8]? {
            guard !context.isCancelled(), ProcessInfo.processInfo.systemUptime - start < 2 else { return nil }
            let request: [UInt8]
            if let metadata {
                guard let bytes = channel.valueRequest(for: metadata) else { return nil }
                request = bytes
            } else {
                request = channel.metadataRequest
            }
            guard request.count == SensorChannel.packetLength else { return nil }
            var length = SensorChannel.packetLength
            var response = [UInt8](repeating: 0, count: length)
            let status = request.withUnsafeBytes { input in
                response.withUnsafeMutableBytes { output in
                    IOConnectCallStructMethod(connection, 2, input.baseAddress, input.count, output.baseAddress, &length)
                }
            }
            return status == KERN_SUCCESS && length == SensorChannel.packetLength ? response : nil
        }
        return probe.findings { channel in
            guard let metadata = query(channel), let result = query(channel, metadata: metadata) else { return nil }
            return channel.decode(metadata: metadata, response: result)
        }
    }
}
#endif
