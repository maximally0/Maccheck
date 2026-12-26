import XCTest
@testable import MacCheckCore

/// Explicit fixture telemetry. These values are never bundled as model baselines.
enum BenchFixture {
    static let normal = BenchSnapshot(thermal: .nominal, pressure: .normal, lowPower: false,
                                      onAC: true, charging: false, percent: 76, batteryC: 25)
    static let battery = BenchSnapshot(thermal: .nominal, pressure: .normal, lowPower: false,
                                       onAC: false, charging: false, percent: 75, batteryC: 30,
                                       currentMA: -1_000, voltageMV: 12_000)
    static let stats = BenchMemoryStats(total: 16 << 30, freeAndInactive: 4 << 30, swapUsed: 0, swapTotal: 0)
    static func trace(drop: Int = 4) -> [BenchBatteryReading] {
        (0...120).map { index in
            BenchBatteryReading(seconds: Double(index * 5), percent: Double(80 - index * drop / 120), watts: nil)
        }
    }
}

final class BenchSafetyTests: XCTestCase {
    func testSafetyBoundaryBeforeWork() {
        let cases = [
            BenchSnapshot(thermal: .serious), BenchSnapshot(thermal: .critical),
            BenchSnapshot(pressure: .warning), BenchSnapshot(pressure: .critical),
            BenchSnapshot(onAC: false, percent: 20), BenchSnapshot(onAC: nil, percent: 5),
            BenchSnapshot(batteryC: 45)
        ]
        for state in cases {
            let session = BenchSession(.cpu, context: RunContext(), capture: { state })
            let result = session.run(preflightSeconds: 0) { XCTFail("Unsafe workload should not start") }
            XCTAssertTrue(result.contains(where: { $0.critical && $0.status == .warning }))
            XCTAssertFalse(result.contains(where: { $0.status == .passed }))
        }
        XCTAssertNoThrow(try BenchSnapshot(thermal: .fair, onAC: false, percent: 21, batteryC: 44.9).checkSafety())
        XCTAssertNoThrow(try BenchSnapshot(onAC: true, percent: 19).checkSafety())
    }

    func testSafetyBoundaryDuringWorkRetainsCompletedMeasurements() {
        var state = BenchFixture.normal
        let session = BenchSession(.gpu, context: RunContext(), capture: { state })
        let observations = session.run(preflightSeconds: 0) {
            session.findings.append(Finding("fixture.partial", .gpu, "Fixture", "Saved"))
            state.thermal = .serious
            try session.poll(force: true)
            XCTFail("Must not continue after a safety stop")
        }
        XCTAssertTrue(observations.contains { $0.id == "fixture.partial" })
        XCTAssertTrue(observations.contains { $0.critical && $0.status == .warning })
        XCTAssertEqual(observations.first { $0.id == "thermal.gpu" }?.status, .warning)
        XCTAssertTrue(session.conditionsChanged)
    }

    func testCancellationDoesNotImplyDefect() {
        var cancelled = false
        let session = BenchSession(.cpu, context: RunContext(isCancelled: { cancelled }),
                                   capture: { BenchFixture.normal })
        let findings = session.run(preflightSeconds: 0) {
            cancelled = true
            try session.poll()
            XCTFail("Cancellation ignored")
        }
        XCTAssertTrue(findings.contains { $0.id == "cpu.stop" && $0.status == .inconclusive })
        XCTAssertFalse(findings.contains { $0.critical || $0.status == .passed })
    }

    func testPriorHardwareFaultStopsLoadButAccountRestrictionDoesNot() {
        for area in [Area.battery, .hardware, .storage, .security] {
            let critical = Finding("fixture", area, "Fixture", "Fault", status: .failed, critical: true)
            var ran = false
            let session = BenchSession(.cpu, context: RunContext(prior: [critical]), capture: { BenchFixture.normal })
            _ = session.run(preflightSeconds: 0) { ran = true }
            XCTAssertEqual(ran, area == .security)
        }
    }

    func testFailureSeverityAndMessagePrivacy() {
        XCTAssertTrue(BenchStop.io("write", EIO).finding(for: .storageSpeed).critical)
        XCTAssertFalse(BenchStop.io("write", ENOSPC).finding(for: .storageSpeed).critical)
        let mismatch = BenchStop.mismatch("CPU").finding(for: .cpu)
        XCTAssertEqual(mismatch.status, .failed)
        XCTAssertTrue(mismatch.critical)
        let session = BenchSession(.memory, context: RunContext(), capture: { BenchFixture.normal })
        let findings = session.run(preflightSeconds: 0) {
            throw NSError(domain: "fixture-secret", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "fixture-secret"])
        }
        XCTAssertFalse(String(describing: findings).contains("fixture-secret"))
    }

    func testTelemetryUnitsAndCounterWrap() {
        XCTAssertEqual(BenchFixture.battery.dischargeWatts, 12)
        XCTAssertNil(BenchSnapshot(currentMA: 100, voltageMV: 12_000).dischargeWatts)
        XCTAssertNil(BenchSnapshot(currentMA: -1_000, voltageMV: 0).dischargeWatts)
        let previous = BenchCPUTicks(user: .max - 1, system: 0, idle: 50, nice: 0)
        let next = BenchCPUTicks(user: 1, system: 2, idle: 55, nice: 0)
        XCTAssertEqual(next.utilization(since: previous), 50)
        XCTAssertNil(previous.utilization(since: previous))
    }

    func testDischargeRequiresHeadroomAndConfirmedUnpluggedPower() {
        for state in [BenchFixture.normal, BenchSnapshot(), BenchSnapshot(onAC: false, charging: true, percent: 80),
                      BenchSnapshot(onAC: false, charging: false, percent: 30)] {
            let session = BenchSession(.discharge, context: RunContext(), capture: { state })
            let results = session.run { try BenchDischarge.run(session, duration: 0.05) }
            XCTAssertTrue(results.contains { $0.id == "discharge.stop" })
            XCTAssertFalse(results.contains { $0.id == "battery.endurance" })
        }
    }

    func testShortDischargeReportsMeasurementWithoutExtrapolating() {
        let session = BenchSession(.discharge, context: RunContext(), capture: { BenchFixture.battery })
        let results = session.run { try BenchDischarge.run(session, duration: 0.1) }
        XCTAssertEqual(results.first { $0.id == "battery.discharge" }?.samples, [75, 75])
        XCTAssertEqual(results.first { $0.id == "battery.endurance" }?.status, .inconclusive)
    }

    func testDischargeStopsWhenExternalPowerReturns() {
        var states = [BenchFixture.battery, BenchFixture.normal]
        let session = BenchSession(.discharge, context: RunContext(), capture: {
            states.isEmpty ? BenchFixture.normal : states.removeFirst()
        })
        let results = session.run { try BenchDischarge.run(session, duration: 0.05) }
        XCTAssertEqual(results.first { $0.id == "discharge.stop" }?.status, .inconclusive)
    }

    func testEnduranceRejectsSparseChangingOrUnstableTraces() throws {
        let readings = BenchFixture.trace()
        let estimate = try XCTUnwrap(BenchEndurance(samples: readings, stable: true))
        XCTAssertEqual(estimate.lowHours, 80.0 / 6 / 5, accuracy: 0.001)
        XCTAssertEqual(estimate.highHours, 80.0 / 6 / 3, accuracy: 0.001)
        XCTAssertNil(BenchEndurance(samples: readings, stable: false))
        XCTAssertNil(BenchEndurance(samples: Array(readings.dropLast()), stable: true))
        XCTAssertNil(BenchEndurance(samples: BenchFixture.trace(drop: 2), stable: true))
        XCTAssertNil(BenchEndurance(samples: BenchFixture.trace(drop: 16), stable: true))
        var gap = readings
        gap.removeSubrange(20...26)
        XCTAssertNil(BenchEndurance(samples: gap, stable: true))
        var rise = readings
        rise[70] = BenchBatteryReading(seconds: 350, percent: 80, watts: nil)
        XCTAssertNil(BenchEndurance(samples: rise, stable: true))
    }
}
