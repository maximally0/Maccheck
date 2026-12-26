import Foundation
#if os(macOS)
import Darwin
#else
import Glibc
#endif

enum BenchPattern: CaseIterable {
    case zero, all, even, odd, index, inverseIndex

    @inline(__always)
    func value(_ index: Int) -> UInt64 {
        switch self {
        case .zero: return 0
        case .all: return .max
        case .even: return 0xaaaa_aaaa_aaaa_aaaa
        case .odd: return 0x5555_5555_5555_5555
        case .index: return UInt64(index) &* 0x9e37_79b9_7f4a_7c15
        case .inverseIndex: return ~(UInt64(index) &* 0x9e37_79b9_7f4a_7c15)
        }
    }

    @inline(never)
    func fill(_ words: UnsafeMutablePointer<UInt64>, range: Range<Int>) {
        for index in range { words[index] = value(index) }
    }

    @inline(never)
    func verify(_ words: UnsafePointer<UInt64>, range: Range<Int>) throws {
        for index in range where words[index] != value(index) {
            throw BenchStop.mismatch("Memory pattern")
        }
    }
}

enum BenchMemory {
    static let mib = 1_048_576
    private static let chunkWords = mib / MemoryLayout<UInt64>.size

    static func budget(stats: BenchMemoryStats, pressure: BenchPressure, extended: Bool) -> Int? {
        guard pressure != .warning, pressure != .critical, let available = stats.freeAndInactive,
              available >= UInt64(512 * mib) else { return nil }
        let cap = pressure == .unavailable ? 32 : (extended ? 128 : 64)
        let amount = min(UInt64(cap * mib), stats.total / 64, available / 8)
        let wholeMiB = Int(amount / UInt64(mib))
        return wholeMiB >= 16 ? wholeMiB * mib : nil
    }

    static func run(_ session: BenchSession, stats: BenchMemoryStats = BenchSystem.memoryStats(),
                    duration: Double? = nil, ceiling: Int = 128 * mib) throws {
        report(stats, session)
        try session.poll(force: true)
        guard let limit = budget(stats: stats, pressure: session.latest.pressure, extended: session.extended) else {
            throw BenchStop.inconclusive("Not enough confirmed memory headroom. Close other apps with permission and retry.")
        }
        let bytes = min(limit, max(1, ceiling / mib) * mib)
        let count = bytes / MemoryLayout<UInt64>.stride
        guard let storage = malloc(bytes) else {
            throw BenchStop.inconclusive("The system declined a small memory allocation.")
        }
        defer { free(storage) }
        let words = storage.bindMemory(to: UInt64.self, capacity: count)
        var initialized = 0
        defer { words.deinitialize(count: initialized) }
        for index in stride(from: 0, to: count, by: chunkWords) {
            try session.poll()
            let amount = min(count - index, chunkWords)
            words.advanced(by: index).initialize(repeating: 0, count: amount)
            initialized += amount
        }

        let patterns = BenchPattern.allCases
        let rounds = session.extended ? 3 : 1
        let totalPasses = patterns.count * rounds
        let start = BenchClock.seconds
        let end = start + (duration ?? Check.memory.estimate(session.context.mode))
        for pass in 0..<totalPasses {
            let pattern = patterns[pass % patterns.count]
            for index in stride(from: 0, to: count, by: chunkWords) {
                try session.poll()
                pattern.fill(words, range: index..<min(index + chunkWords, count))
            }
            for index in stride(from: 0, to: count, by: chunkWords) {
                try session.poll()
                try pattern.verify(words, range: index..<min(index + chunkWords, count))
            }
            let fraction = Double(pass + 1) / Double(totalPasses)
            session.progress(fraction * 0.3, "Verifying memory pattern \(pass + 1) of \(totalPasses)")
            session.sample("Pattern verification", fraction * 100, "%")
        }
        let coverage = "\(bytes / mib) MiB · \(totalPasses) passes"
        session.findings.append(Finding("memory.patterns", .memory, "Memory pattern verification", coverage,
                                        status: .passed,
                                        detail: "All tested words matched. macOS controls physical page placement. This limited app test cannot rule out RAM faults.",
                                        source: session.source))
        let copyStart = BenchClock.seconds
        let half = bytes / 2
        // Use different page offsets so the system cannot satisfy a large copy by remapping whole pages.
        let offset = 64
        let payload = half - offset
        let second = words.advanced(by: count / 2 + offset / MemoryLayout<UInt64>.size)
        var samples = [Double]()
        defer { session.partial("memory.bandwidth", "Memory copy", "GiB/s", samples) }
        repeat {
            let window = BenchClock.seconds
            var seconds = 0.0
            var copies = 0
            repeat {
                try session.poll()
                words[0] &+= 1
                words[payload / MemoryLayout<UInt64>.size - 1] &-= 1
                seconds += timedCopy(from: words, to: second, bytes: payload)
                guard memcmp(words, second, payload) == 0 else { throw BenchStop.mismatch("Memory copy") }
                copies += 1
            } while BenchClock.seconds < min(window + 0.25, end)
            if seconds > 0 {
                let rate = Double(copies) * Double(payload) / seconds / 1_073_741_824
                samples.append(rate)
                session.sample("Memory copy", rate, "GiB/s")
            }
            let progress = (BenchClock.seconds - copyStart) / max(0.001, end - copyStart)
            session.progress(0.3 + 0.7 * progress, "Copying and checking \(half / mib) MiB blocks")
        } while BenchClock.seconds < end
        try session.metric("memory.bandwidth", "Memory copy", "GiB/s", samples,
                           method: "Single-thread memcpy of \(payload) bytes. Includes cache effects, excludes verification.",
                           workingSetBytes: bytes)
    }

    @inline(never)
    private static func timedCopy(from: UnsafePointer<UInt64>, to: UnsafeMutablePointer<UInt64>, bytes: Int) -> Double {
        let start = BenchClock.seconds
        memcpy(to, from, bytes)
        return BenchClock.seconds - start
    }

    private static func report(_ stats: BenchMemoryStats, _ session: BenchSession) {
        func gib(_ value: UInt64) -> String { BenchFormat.number(Double(value) / 1_073_741_824, 2) + " GiB" }
        session.findings.append(Finding("memory.total", .memory, "Physical memory", gib(stats.total),
                                        source: "ProcessInfo.physicalMemory", confidence: .high))
        session.findings.append(Finding("memory.available", .memory, "Free and inactive memory",
                                        stats.freeAndInactive.map(gib) ?? "Unavailable",
                                        status: stats.freeAndInactive == nil ? .unsupported : .info,
                                        detail: "Approximate headroom. Some inactive pages may require paging to reclaim.",
                                        source: "Mach VM statistics", confidence: .low))
        let pressure = session.latest.pressure
        session.findings.append(Finding("memory.pressure", .memory, "Initial memory pressure", pressure.name,
                                        status: pressure == .unavailable ? .unsupported : .info,
                                        source: "kern.memorystatus_vm_pressure_level"))
        if let used = stats.swapUsed, let total = stats.swapTotal {
            session.findings.append(Finding("memory.swap", .memory, "Swap used", "\(gib(used)) of \(gib(total))",
                                            detail: "Existing swap use alone does not prove a memory fault.",
                                            source: "vm.swapusage"))
        } else {
            session.findings.append(Finding("memory.swap", .memory, "Swap used", "Unavailable", status: .unsupported))
        }
    }
}
