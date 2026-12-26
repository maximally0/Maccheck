import Foundation

/// A single ordered queue keeps benchmarks from contending with each other.
public struct ScanPlan: Sendable {
    public let mode: Mode
    public let checks: [Check]

    public init(mode: Mode, selection: Set<Check>) {
        var available = selection
        if available.contains(where: \.isWorkload) {
            available.formUnion([.battery, .thermal])
        }
        if available.contains(.storageSpeed) || available.contains(.filesystem) {
            available.insert(.storageInfo)
        }
        if available.contains(.sensors) { available.formUnion([.hardware, .thermal]) }
        self.mode = mode
        self.checks = Check.allCases.filter(available.contains)
    }

    public var estimatedSeconds: Double {
        checks.reduce(0) { $0 + $1.estimate(mode) }
    }
    public var writesMiB: Int {
        checks.contains(.storageSpeed) ? BenchFilePlan(extended: mode == .forensic).writeLimit / 1_048_576 : 0
    }
    public var safetyText: String {
        var instructions = [
            "Ask the owner before inspecting. Use a dry, flat, well-ventilated surface. Do not test a wet, swollen or unusually hot Mac.",
            "MacCheck reads system and hardware metadata locally. It never uploads a report."
        ]
        if checks.contains(where: \.isWorkload) {
            instructions.append("Workloads can generate heat and use battery power. Stay nearby. Stop if anything seems wrong.")
        }
        if checks.contains(.memory) { instructions.append("Memory testing uses up to 128 MiB, subject to available memory.") }
        if writesMiB > 0 { instructions.append("The disk test writes up to \(writesMiB) MiB to a temporary file of at most 64 MiB. It is unlinked before any data is written.") }
        if checks.contains(.sensors) {
            instructions.append("You selected additional fan and temperature readings. MacCheck requests fixed, read-only SMC sensor values through IOKit, including about every five seconds during workloads if available. Apple does not document these model-specific keys. Readings may be missing or inaccurate. No fan or power controls are changed.")
        }
        if checks.contains(.filesystem) { instructions.append("Read-only filesystem verification may briefly slow or pause the Mac. Save work first. No repair is attempted.") }
        if checks.contains(.discharge) { instructions.append("Leave the charger connected for performance tests. You will be asked before a separate 10-minute unplugged test.") }
        return instructions.joined(separator: "\n\n")
    }

    public func progress(active: Check?, fraction: Double, finished: [Check]) -> Double {
        guard estimatedSeconds > 0 else { return 0 }
        let done = Set(finished)
        let partial = fraction.isFinite ? min(1, max(0, fraction)) : 0
        let weight = checks.reduce(0.0) { total, check in
            total + check.estimate(mode) * (done.contains(check) ? 1 : check == active ? partial : 0)
        }
        return min(1, weight / estimatedSeconds)
    }

    public static func shouldStop(after results: [Finding]) -> Bool {
        results.contains { row in
            row.area != .security && (row.critical ||
                (row.status == .failed && [.cpu, .gpu, .memory, .storage].contains(row.area)))
        }
    }

    public static func run(_ check: Check, context: RunContext) -> [Finding] {
        guard !context.isCancelled() else { return [] }
        if check.isWorkload {
            guard !shouldStop(after: context.prior) else {
                return [Finding("\(check.id).blocked", check.area, check.title, "Skipped for safety",
                                status: .skipped, source: "MacCheck safety checks")]
            }
            return BenchmarkEngine.run(check, context: context)
        }
        return ProbeEngine.run(check, context: context)
    }
}

public final class Cancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    public init() {}
    public func cancel() {
        lock.lock()
        stopped = true
        lock.unlock()
    }
    public var requested: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }
}
