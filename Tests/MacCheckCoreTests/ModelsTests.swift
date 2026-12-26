import XCTest
@testable import MacCheckCore

final class ModelsTests: XCTestCase {
    func testQuickDoesNotLoadHardware() {
        XCTAssertTrue(Mode.quick.checks.allSatisfy { !$0.isWorkload && $0 != .filesystem })
        XCTAssertTrue(Mode.standard.checks.isSuperset(of: Mode.quick.checks))
        XCTAssertTrue(Mode.forensic.checks.isSuperset(of: Mode.standard.checks))
        XCTAssertFalse(Mode.standard.checks.contains(.discharge))
        XCTAssertFalse(Mode.forensic.checks.contains(.filesystem))
    }

    func testEveryCheckHasAnEstimate() {
        for mode in Mode.allCases {
            for check in Check.allCases { XCTAssertGreaterThan(check.estimate(mode), 0) }
        }
    }

    func testSafetyPrerequisitesAndWriteBudgetsFollowSelection() {
        for mode in Mode.allCases {
            XCTAssertFalse(mode.checks.contains(.sensors))
            let extra = ScanPlan(mode: mode, selection: [.sensors])
            XCTAssertEqual(extra.checks, [.hardware, .thermal, .sensors])
            XCTAssertTrue(extra.safetyText.contains("SMC"))
            let disk = ScanPlan(mode: mode, selection: [.storageSpeed])
            XCTAssertEqual(disk.checks, [.battery, .storageInfo, .thermal, .storageSpeed])
            XCTAssertGreaterThan(disk.writesMiB, 0)
            XCTAssertTrue(disk.safetyText.contains("\(disk.writesMiB) MiB"))
            XCTAssertEqual(ScanPlan(mode: mode, selection: [.cpu, .gpu]).writesMiB, 0)
        }
    }

    func testCancellationProgressAndSafety() {
        let plan = ScanPlan(mode: .standard, selection: [.cpu])
        XCTAssertEqual(plan.progress(active: .battery, fraction: .nan, finished: []), 0)
        XCTAssertEqual(plan.progress(active: .cpu, fraction: 10, finished: [.battery, .thermal]), 1)
        XCTAssertEqual(plan.progress(active: nil, fraction: 0, finished: [.battery, .battery]),
                       plan.progress(active: nil, fraction: 0, finished: [.battery]))
        let token = Cancellation()
        token.cancel()
        XCTAssertTrue(ScanPlan.run(.cpu, context: RunContext(isCancelled: { token.requested })).isEmpty)
        let hot = Finding("thermal.limit", .thermal, "Heat", "Stop", status: .warning, critical: true)
        XCTAssertTrue(ScanPlan.shouldStop(after: [hot]))
        XCTAssertEqual(ScanPlan.run(.gpu, context: RunContext(prior: [hot])).first?.status, .skipped)
    }

    func testObservationEncodingIsStable() throws {
        let result = Finding("test", .hardware, "Fixture", "Apple M1", samples: [.nan, 0.3, .infinity])
        let encoded = try JSONEncoder().encode(result)
        XCTAssertEqual(result.samples, [0.3])
        XCTAssertEqual(result, try JSONDecoder().decode(Finding.self, from: encoded))
    }
}
