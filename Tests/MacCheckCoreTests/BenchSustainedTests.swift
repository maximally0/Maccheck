#if os(Linux) && MACCHECK_LONG_TESTS
import XCTest
@testable import MacCheckCore

/// Explicit opt-in integration checks for timing, resource lifetime and report completeness.
/// The Linux host performs real work. Battery and macOS environmental inputs are fixtures.
/// No measurements from these tests are valid references for a Mac.
final class BenchSustainedTests: XCTestCase {
    func testFullStandardIntervalsWithFixtureTelemetry() throws {
        let cases: [(Check, String)] = [(.cpu, "cpu.validation"), (.memory, "memory.patterns"),
                                       (.storageSpeed, "storage.validation")]
        for (check, validation) in cases {
            let session = BenchSession(check, context: RunContext(), capture: { BenchFixture.normal })
            let findings = session.run {
                switch check {
                case .cpu: try BenchCPU.run(session, workers: 2)
                case .memory: try BenchMemory.run(session, stats: BenchFixture.stats)
                case .storageSpeed:
                    try BenchStorage.withPrivateFile(in: FileManager.default.temporaryDirectory) { fd in
                        try BenchStorage.exercise(session, file: fd, plan: BenchFilePlan(extended: false))
                    }
                default: XCTFail("Unexpected workload")
                }
            }
            XCTAssertEqual(findings.first { $0.id == validation }?.status, .passed)
            XCTAssertFalse(findings.contains { $0.critical })
            XCTAssertEqual(Set(findings.map(\.id)).count, findings.count)
            for row in findings {
                XCTAssertTrue(row.samples.allSatisfy(\.isFinite))
                if row.id.hasSuffix(".comparison") { XCTAssertEqual(row.status, .inconclusive) }
            }
            if check == .cpu {
                XCTAssertGreaterThan(findings.first { $0.id == "cpu.multi" }?.samples.count ?? 0, 60)
            }
            if check == .storageSpeed {
                XCTAssertTrue(findings.contains { $0.id == validation && $0.value.contains("204.00 MiB") })
            }
        }
    }

    func testTenMinuteControlledLoopWithSyntheticBattery() throws {
        let start = BenchClock.seconds
        let session = BenchSession(.discharge, context: RunContext(), capture: {
            var state = BenchFixture.battery
            state.percent = 80 - floor((BenchClock.seconds - start) / 140)
            return state
        })
        let observations = session.run { try BenchDischarge.run(session) }
        XCTAssertFalse(observations.contains { $0.critical })
        XCTAssertGreaterThanOrEqual(observations.first { $0.id == "battery.discharge" }?.samples.count ?? 0, 110)
        XCTAssertEqual(observations.first { $0.id == "battery.endurance" }?.confidence, .low)
        XCTAssertEqual(observations.first { $0.id == "battery.endurance" }?.status, .info)
        var inspection = Inspection()
        inspection.mode = .forensic
        inspection.selected = [.discharge]
        inspection.completed = [.discharge]
        inspection.phase = .completed
        inspection.measurements = observations
        let report = Report(inspection)
        let reopened = try Report.reopen(Report.encode(report))
        XCTAssertEqual(reopened.measurements.first { $0.id == "thermal.discharge" }?.samples,
                       observations.first { $0.id == "thermal.discharge" }?.samples)
        XCTAssertTrue(try report.zip().starts(with: [0x50, 0x4b, 0x03, 0x04]))
    }
}
#endif
