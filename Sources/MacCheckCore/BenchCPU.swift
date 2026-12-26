import Foundation
import Dispatch

/// One object per dispatch index. No worker writes another lane's counters.
private final class BenchCPULane: @unchecked Sendable {
    var batches = 0
    var mismatch = false

    func work(until deadline: Double, index: Int) {
        while BenchClock.seconds < deadline {
            let vector = BenchCPU.testVectors[(index + batches) % BenchCPU.testVectors.count]
            if BenchCPU.mix(vector.seed) != vector.expected {
                mismatch = true
                return
            }
            batches += 1
        }
    }
}

enum BenchCPU {
    static let iterations = 262_144
    // Independent scalar reference vectors, not hardware performance expectations.
    static let testVectors: [(seed: UInt32, expected: UInt32)] = [
        (1, 3_468_016_671), (23, 3_562_677_113), (127, 2_432_004_255), (4_095, 2_337_106_198),
        (65_535, 3_982_865_116), (65_537, 2_571_190_451), (45_219_823, 2_817_195_088), (2_971_215_073, 1_932_584_847)
    ]

    @inline(never)
    static func mix(_ seed: UInt32) -> UInt32 {
        var value = seed
        for i in 0..<iterations {
            value ^= value << 13
            value = (value &+ UInt32(truncatingIfNeeded: i)) &* 1_664_525 &+ 1_013_904_223
            value ^= value >> 7
        }
        return value
    }

    static func run(_ session: BenchSession, seconds: Double? = nil, workers requestedWorkers: Int? = nil) throws {
        let total = seconds ?? Check.cpu.estimate(session.context.mode)
        let workers = max(1, min(32, requestedWorkers ?? ProcessInfo.processInfo.activeProcessorCount))
        if let mhz = BenchSystem.clockMHz() {
            session.findings.append(Finding("cpu.frequency", .cpu, "Reported CPU frequency",
                                            "\(BenchFormat.number(mhz, 0)) MHz",
                                            detail: "Declared system value. Actual per-core clocks can vary.",
                                            source: "hw.cpufrequency"))
        } else {
            session.findings.append(Finding("cpu.frequency", .cpu, "CPU frequency", "Unavailable",
                                            status: .unsupported, detail: "No public live frequency reading on this configuration."))
        }
        try phase(session, workers: 1, offset: 0, duration: total * 0.2, total: total)
        try phase(session, workers: workers, offset: total * 0.2, duration: total * 0.8, total: total)
        session.findings.append(Finding("cpu.validation", .cpu, "CPU arithmetic verification", "All completed batches matched",
                                        status: .passed, detail: "32-bit integer workload. Scheduling is controlled by macOS.",
                                        source: session.source, confidence: .high))
    }

    private static func phase(_ session: BenchSession, workers: Int, offset: Double,
                              duration: Double, total: Double) throws {
        let id = offset == 0 ? "cpu.single" : "cpu.multi"
        let title = offset == 0 ? "Single CPU thread" : "Multiple CPU threads"
        let start = BenchClock.seconds
        let stop = start + duration
        let unit = "M iterations/s"
        var samples = [Double]()
        defer { session.partial(id, title, unit, samples) }
        var iteration = 0
        repeat {
            try session.poll()
            let lanes = (0..<workers).map { _ in BenchCPULane() }
            let sampleStart = BenchClock.seconds
            let sampleEnd = min(stop, sampleStart + 1)
            repeat {
                // Return to the controller about four times per second to allow fast cancellation.
                let deadline = min(sampleEnd, BenchClock.seconds + 0.25)
                let seedIndex = iteration
                DispatchQueue.concurrentPerform(iterations: workers) { index in
                    lanes[index].work(until: deadline, index: index + seedIndex)
                }
                if lanes.contains(where: \.mismatch) { throw BenchStop.mismatch("CPU integer calculation") }
                try session.poll()
                session.progress((offset + BenchClock.seconds - start) / total, workers == 1 ? title : "\(title) · \(workers) workers")
            } while BenchClock.seconds < sampleEnd
            let elapsed = BenchClock.seconds - sampleStart
            let count = lanes.reduce(0) { $0 + $1.batches }
            // Omit a tiny final window when clocks or scheduling split a nominal second.
            if count > 0, elapsed > 0, elapsed >= 0.5 || samples.isEmpty {
                let value = Double(count) * Double(iterations) / elapsed / 1_000_000
                samples.append(value)
                session.sample(title, value, unit)
            }
            iteration += 1
        } while BenchClock.seconds < stop
        try session.metric(id, title, unit, samples,
                           method: "\(workers) scheduled worker(s), \(BenchFormat.number(duration)) s of verified serial integer chains.")
    }
}
