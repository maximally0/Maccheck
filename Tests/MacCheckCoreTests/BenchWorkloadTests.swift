import XCTest
@testable import MacCheckCore
#if os(macOS)
import Metal
import Darwin
#else
import Glibc
#endif

final class BenchWorkloadTests: XCTestCase {
    func testCPUCalculationMatchesIndependentVectors() {
        for vector in BenchCPU.testVectors {
            XCTAssertEqual(BenchCPU.mix(vector.seed), vector.expected)
        }
    }

    func testShortCPURunUsesRealWorkWithFixtureTelemetry() {
        var samples = [Double]()
        var progress = [Double]()
        let context = RunContext(progress: { progress.append($0); _ = $1 },
                                 sample: { _, value, _ in samples.append(value) })
        let session = BenchSession(.cpu, context: context, capture: { BenchFixture.normal })
        let results = session.run(preflightSeconds: 0) { try BenchCPU.run(session, seconds: 0.45, workers: 2) }
        XCTAssertEqual(results.first { $0.id == "cpu.validation" }?.status, .passed)
        for id in ["cpu.single", "cpu.multi"] {
            XCTAssertTrue(results.contains { $0.id == id && !$0.samples.isEmpty })
            XCTAssertEqual(results.first { $0.id == "\(id).comparison" }?.status, .inconclusive)
        }
        XCTAssertFalse(samples.isEmpty)
        XCTAssertTrue(samples.allSatisfy { $0.isFinite && $0 > 0 })
        XCTAssertEqual(progress.first, 0)
        XCTAssertEqual(progress.last, 1)
        XCTAssertTrue(progress.allSatisfy { (0...1).contains($0) })
        XCTAssertEqual(Set(results.map(\.id)).count, results.count)
    }

    func testGPUScalarReferencesIncludingUIntOverflow() {
        XCTAssertEqual(BenchGPUReference.word(index: 0, salt: 1), 4_073_077_201)
        XCTAssertEqual(BenchGPUReference.word(index: 1, salt: 2_147_483_648), 2_013_126_155)
        XCTAssertEqual(BenchGPUReference.word(index: 255, salt: .max), 785_095_614)
        XCTAssertEqual(BenchGPUReference.word(index: 395, salt: 2_943), 3_835_723_887)
        XCTAssertEqual(BenchGPUReference.pixel(index: 0, salt: 1), 0xffff_00ff)
        XCTAssertEqual(BenchGPUReference.pixel(index: 1, salt: 1), 0xff00_00ff)
        XCTAssertEqual(BenchGPUReference.pixel(index: 0, salt: .max), 0xffff_ffff)
        XCTAssertEqual(BenchGPUReference.pixel(index: 1_048_575, salt: 3), 0xffff_00ff)
    }

    func testDriverUtilizationRejectsBooleansAndInvalidPercentages() {
        XCTAssertEqual(BenchGPUReference.utilization(0), 0)
        XCTAssertEqual(BenchGPUReference.utilization(62.5), 62.5)
        XCTAssertEqual(BenchGPUReference.utilization(100), 100)
        for invalid: Any in [true, false, "45%", -0.1, 101, Double.nan, Double.infinity] {
            XCTAssertNil(BenchGPUReference.utilization(invalid))
        }
    }

    func testCancellationPreservesOnlyCompletedCPUSamplesWithoutScoring() throws {
        var cancelled = false
        let context = RunContext(isCancelled: { cancelled }, sample: { _, _, _ in cancelled = true })
        let session = BenchSession(.cpu, context: context, capture: { BenchFixture.normal })
        let results = session.run(preflightSeconds: 0) { try BenchCPU.run(session, seconds: 20, workers: 1) }
        let metric = results.first { $0.id == "cpu.single.partial" }
        XCTAssertEqual(metric?.samples.count, 1)
        XCTAssertEqual(metric?.status, .inconclusive)
        XCTAssertEqual(results.first { $0.id == "cpu.stop" }?.value, "Cancelled")
        XCTAssertFalse(results.contains { $0.id.hasSuffix(".comparison") || $0.id == "cpu.validation" })

        var inspection = Inspection()
        inspection.mode = .standard
        inspection.selected = [.cpu]
        inspection.phase = .cancelled
        inspection.measurements = results
        let report = Report(inspection)
        XCTAssertNil(report.assessment.score)
        let files = try report.files()
        struct ExportedMetrics: Decodable {
            let version: String
            let measurements: [Finding]
        }
        let data = try XCTUnwrap(files["benchmark-results.json"])
        let exported = try JSONDecoder().decode(ExportedMetrics.self, from: data)
        XCTAssertEqual(exported.version, BenchmarkEngine.version)
        XCTAssertEqual(exported.measurements.first { $0.id == "cpu.single.partial" }?.samples, metric?.samples)
        let reopened = try Report.reopen(XCTUnwrap(files["report.json"]))
        XCTAssertEqual(reopened.phase, .cancelled)
        XCTAssertEqual(reopened.measurements.first { $0.id == "cpu.single.partial" }?.status, .inconclusive)
        XCTAssertNil(reopened.assessment().score)
    }

    func testMemoryBudgetIsBoundedAndFailsClosed() {
        let stats = BenchFixture.stats
        let mib = BenchMemory.mib
        XCTAssertEqual(BenchMemory.budget(stats: stats, pressure: .normal, extended: false), 64 * mib)
        XCTAssertEqual(BenchMemory.budget(stats: stats, pressure: .normal, extended: true), 128 * mib)
        XCTAssertEqual(BenchMemory.budget(stats: stats, pressure: .unavailable, extended: true), 32 * mib)
        XCTAssertNil(BenchMemory.budget(stats: stats, pressure: .warning, extended: false))
        XCTAssertNil(BenchMemory.budget(stats: stats, pressure: .critical, extended: true))
        for available in [nil, 0, UInt64(511 * mib)] {
            let limited = BenchMemoryStats(total: 8 << 30, freeAndInactive: available, swapUsed: nil, swapTotal: nil)
            XCTAssertNil(BenchMemory.budget(stats: limited, pressure: .normal, extended: false))
        }
        let small = BenchMemoryStats(total: 2 << 30, freeAndInactive: 1 << 30, swapUsed: nil, swapTotal: nil)
        XCTAssertEqual(BenchMemory.budget(stats: small, pressure: .normal, extended: true), 32 * mib)
    }

    func testEveryMemoryPatternDetectsBitFlips() throws {
        let words = UnsafeMutablePointer<UInt64>.allocate(capacity: 10_000)
        words.initialize(repeating: 0, count: 10_000)
        defer { words.deinitialize(count: 10_000); words.deallocate() }
        for pattern in BenchPattern.allCases {
            pattern.fill(words, range: 0..<10_000)
            try pattern.verify(words, range: 0..<10_000)
            words[4_205] ^= 1 << 60
            XCTAssertThrowsError(try pattern.verify(words, range: 0..<10_000)) { error in
                let stop = error as? BenchStop
                XCTAssertTrue(stop?.finding(for: .memory).critical == true)
            }
        }
    }

    func testShortMemoryRunUsesRealAllocationWithFixtureHeadroom() {
        let session = BenchSession(.memory, context: RunContext(), capture: { BenchFixture.normal })
        let results = session.run(preflightSeconds: 0) {
            try BenchMemory.run(session, stats: BenchFixture.stats, duration: 0.15, ceiling: 2 * BenchMemory.mib)
        }
        XCTAssertEqual(results.first { $0.id == "memory.patterns" }?.status, .passed)
        XCTAssertTrue(results.contains { $0.id == "memory.bandwidth" && !$0.samples.isEmpty })
        XCTAssertFalse(results.contains { $0.critical })
    }

    func testStorageBudgetAndRandomSchedule() {
        for extended in [false, true] {
            let plan = BenchFilePlan(extended: extended, fileMiB: Int.max, randomOperations: Int.max)
            XCTAssertEqual(plan.fileSize, 64 * BenchFilePlan.block)
            XCTAssertEqual(plan.writeLimit, (extended ? 476 : 204) * BenchFilePlan.block)
            let pages = plan.pages(seed: 10)
            XCTAssertEqual(Set(pages).count, plan.randomOperations)
            XCTAssertTrue(pages.allSatisfy { (0..<plan.pageCount).contains($0) })
            XCTAssertEqual(pages, plan.pages(seed: 10))
            XCTAssertNotEqual(pages, plan.pages(seed: 11))
        }
    }

    private func withDirectory(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("maccheck-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    func testRealSmallFileRoundTripAndUnlink() throws {
        try withDirectory { folder in
            let session = BenchSession(.storageSpeed, context: RunContext(), capture: { BenchFixture.normal })
            let plan = BenchFilePlan(extended: false, fileMiB: 2, randomOperations: 128)
            let findings = session.run(preflightSeconds: 0) {
                try BenchStorage.withPrivateFile(in: folder) { fd in
                    XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
                    #if os(macOS)
                    XCTAssertEqual(fcntl(fd, F_NOCACHE, 1), 0)
                    #endif
                    try BenchStorage.exercise(session, file: fd, plan: plan)
                    XCTAssertEqual(lseek(fd, 0, SEEK_END), off_t(plan.fileSize))
                }
            }
            XCTAssertEqual(findings.first { $0.id == "storage.validation" }?.status, .passed)
            for metric in ["sequentialRead", "sequentialWrite", "randomRead", "randomWrite"] {
                XCTAssertEqual(findings.first { $0.id == "storage.\(metric)" }?.samples.count, plan.passes)
            }
            XCTAssertEqual(findings.first { $0.id == "storage.write.latency" }?.samples.count, plan.passes)
            XCTAssertEqual(findings.first { $0.id == "storage.read.latency" }?.samples.count, plan.passes)
        }
    }

    func testCancellationLeavesNoTemporaryFile() throws {
        try withDirectory { folder in
            var polls = 0
            let context = RunContext(isCancelled: { polls += 1; return polls >= 3 })
            let session = BenchSession(.storageSpeed, context: context, capture: { BenchFixture.normal })
            let result = session.run(preflightSeconds: 0) {
                try BenchStorage.withPrivateFile(in: folder) { fd in
                    try BenchStorage.exercise(session, file: fd, plan: BenchFilePlan(extended: false, fileMiB: 2))
                }
            }
            XCTAssertEqual(result.first { $0.id == "storageSpeed.stop" }?.value, "Cancelled")
            XCTAssertFalse(result.contains { $0.id == "storage.validation" })
        }
    }

    func testPartialStorageReportsExcludeUnverifiedWrites() throws {
        try withDirectory { folder in
            var cancelled = false
            let context = RunContext(isCancelled: { cancelled }, sample: { label, _, _ in
                if label == "Random write" { cancelled = true }
            })
            let session = BenchSession(.storageSpeed, context: context, capture: { BenchFixture.normal })
            let results = session.run(preflightSeconds: 0) {
                try BenchStorage.withPrivateFile(in: folder) { fd in
                    try BenchStorage.exercise(session, file: fd, plan: BenchFilePlan(extended: false, fileMiB: 1))
                }
            }
            let partials = results.filter { $0.id.hasSuffix(".partial") }
            XCTAssertEqual(partials.map(\.id), ["storage.sequentialRead.partial", "storage.sequentialWrite.partial"])
            XCTAssertTrue(partials.allSatisfy { $0.status == .inconclusive && $0.samples.count == 1 })
            XCTAssertEqual(results.first { $0.id == "storageSpeed.stop" }?.value, "Cancelled")
            XCTAssertFalse(results.contains { $0.id == "storage.validation" || $0.id.hasSuffix(".comparison") })
        }
    }

    func testPublicEntryPointPreCancelledOrUnsupported() {
        let context = RunContext(isCancelled: { true })
        for check in Check.allCases {
            let result = BenchmarkEngine.run(check, context: context)
            if !check.isWorkload {
                XCTAssertTrue(result.isEmpty)
                continue
            }
            #if os(macOS)
            XCTAssertEqual(result.first?.value, "Cancelled")
            #else
            XCTAssertEqual(result.first?.status, .unsupported)
            #endif
            XCTAssertFalse(result.contains { $0.critical || $0.status == .passed })
        }
    }

    #if os(macOS)
    func testMacReadOnlyTelemetry() {
        let stats = BenchSystem.memoryStats()
        XCTAssertGreaterThan(stats.total, 0)
        if let free = stats.freeAndInactive { XCTAssertLessThanOrEqual(free, stats.total) }
        let monitor = BenchPressureMonitor()
        let snapshot = monitor.capture()
        if let percentage = snapshot.percent { XCTAssertTrue((0...100).contains(percentage)) }
        _ = BenchSystem.cpuTicks()
        _ = BenchSystem.clockMHz()
        _ = BenchSystem.displayAwake()
        let known = Finding("thermal.sensor.cpu", .thermal, "Fixture selection", "Legacy only", samples: [20])
        let sensors = BenchSensorSample.read(RunContext(prior: [known]), pressure: snapshot.thermal)
        XCTAssertFalse(sensors.hasSMC)
        if let peak = sensors.cpuC { XCTAssertTrue((1...130).contains(peak)) }
        if let peak = sensors.gpuC { XCTAssertTrue((1...130).contains(peak)) }
        if let rpm = sensors.fanRPM { XCTAssertTrue((0...20_000).contains(rpm)) }
    }

    /// A real Metal invocation where available. Hosted macOS runners may have no GPU.
    func testMetalIfAvailableAndSafe() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("No Metal device on this runner.") }
        let snapshot = BenchSnapshot.capture()
        guard (try? snapshot.checkSafety()) != nil else { throw XCTSkip("System is under pressure.") }
        let session = BenchSession(.gpu, context: RunContext())
        let results = session.run { try BenchGPU.run(session, seconds: 0.5) }
        XCTAssertEqual(results.first { $0.id == "gpu.utilization" }?.title, "GPU utilization")
        XCTAssertEqual(Set(results.map(\.id)).count, results.count)
        XCTAssertEqual(results.first { $0.id == "gpu.validation" }?.status, .passed,
                       results.map { $0.title + " " + $0.detail }.joined(separator: " · "))
    }
    #endif
}
