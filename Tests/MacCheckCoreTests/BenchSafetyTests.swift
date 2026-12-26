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

    func testExposedSensorPeaksAreBoundedAndHighTemperatureStopsLoad() {
        let sample = BenchSensorSample([
            Finding("thermal.sensor.cpu", .thermal, "CPU", "Fixture", samples: [75, 80, 131]),
            Finding("thermal.sensor.gpu", .thermal, "GPU", "Fixture", samples: [70, 105]),
            Finding("thermal.fans", .thermal, "Fans", "Fixture", samples: [-1, 1_200, 2_400, 50_000]),
            Finding("unrelated", .thermal, "Other", "Fixture", samples: [128])
        ])
        XCTAssertEqual(sample.cpuC, 80)
        XCTAssertEqual(sample.gpuC, 105)
        XCTAssertEqual(sample.fanRPM, 2_400)
        var state = BenchFixture.normal
        state.sensors = sample
        let session = BenchSession(.cpu, context: RunContext(), capture: { state })
        let results = session.run(preflightSeconds: 0) { XCTFail("Should stop before work") }
        XCTAssertTrue(results.contains { $0.critical })
        XCTAssertEqual(results.first { $0.id == "thermal.cpu.peak.fans" }?.samples, [2_400])
        XCTAssertEqual(results.first { $0.id == "thermal.cpu.peak.gpu" }?.samples, [105])
        XCTAssertFalse(BenchSensorSample([]).hasValues)
    }

    func testOptionalSensorMapsAreSeparateAndRequireUsablePriorEvidence() {
        let unsupported = BenchSensorSample([
            Finding("thermal.smc", .thermal, "Fixture", "Unavailable", status: .unsupported),
            Finding("thermal.smc.cpu", .thermal, "Fixture", "Invalid", status: .unsupported, samples: [90]),
            Finding("thermal.smc.gpu", .thermal, "Fixture", "Private", sensitive: true, samples: [90])
        ])
        XCTAssertFalse(unsupported.hasSMC)
        let sample = BenchSensorSample([
            Finding("thermal.sensor.cpu", .thermal, "Fixture", "CPU", samples: [75]),
            Finding("thermal.smc.cpu", .thermal, "Fixture", "Mapped CPU", samples: [82, 91]),
            Finding("thermal.smc.gpu", .thermal, "Fixture", "Mapped GPU", samples: [105]),
            Finding("thermal.smc.fans", .thermal, "Fixture", "Mapped fan", samples: [2_200])
        ])
        XCTAssertTrue(sample.hasLegacy)
        XCTAssertTrue(sample.hasSMC)
        XCTAssertEqual(sample.cpuC, 75)
        XCTAssertEqual(sample.smcCPU, 91)
        XCTAssertEqual(sample.smcRPM, 2_200)
        XCTAssertTrue(sample.exceedsLimit)
        var state = BenchFixture.normal
        state.sensors = sample
        let session = BenchSession(.gpu, context: RunContext(), capture: { state })
        let results = session.run(preflightSeconds: 0) { XCTFail("Unsafe sensor reading") }
        XCTAssertTrue(results.contains { $0.critical })
        XCTAssertEqual(results.first { $0.id == "thermal.gpu.peak.cpu" }?.source, "I/O Registry · IOHWSensor")
        XCTAssertEqual(results.first { $0.id == "thermal.gpu.peak.smc.cpu" }?.source, "Optional AppleSMC")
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
        let prior = Finding("fixture", .storage, "Fixture", "Fault", status: .failed)
        let blocked = BenchSession(.cpu, context: RunContext(prior: [prior]), capture: { BenchFixture.normal })
        let rows = blocked.run(preflightSeconds: 0) { XCTFail("Direct use must honor the same safety rules as the plan") }
        XCTAssertEqual(rows.first?.status, .inconclusive)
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

    func testCPULimitsRespectTypesAndPowerSaving() {
        let invalid = BenchCPULimits(["CPU_Speed_Limit": true, "CPU_Scheduler_Limit": -1, "CPU_Available_CPUs": "3"])
        XCTAssertNil(invalid.speed)
        XCTAssertNil(invalid.scheduler)
        XCTAssertNil(invalid.available)
        let values = BenchCPULimits(["CPU_Speed_Limit": 80, "CPU_Scheduler_Limit": 100, "CPU_Available_CPUs": 4])
        XCTAssertTrue(values.restricted)
        var power = BenchFixture.battery
        power.lowPower = true
        power.limits = values
        let run = BenchSession(.cpu, context: RunContext(), capture: { power })
        let results = run.run(preflightSeconds: 0) {}
        XCTAssertEqual(results.first { $0.id == "thermal.cpu.speed" }?.status, .info)
        XCTAssertEqual(results.first { $0.id == "thermal.cpu.available" }?.value, "4 minimum")
        XCTAssertFalse(results.contains { $0.critical })
    }

    func testThermalEvidenceRequiresSimultaneousPolicyAndPressureReadings() {
        for overlap in [true, false] {
            var state = BenchFixture.normal
            let session = BenchSession(.cpu, context: RunContext(), capture: { state })
            let rows = session.run(preflightSeconds: 0) {
                state.limits = BenchCPULimits(["CPU_Speed_Limit": 78, "CPU_Scheduler_Limit": 100])
                state.thermal = overlap ? .fair : .nominal
                try session.poll(force: true)
                state.thermal = .fair
                state.limits = BenchCPULimits(["CPU_Speed_Limit": 100, "CPU_Scheduler_Limit": 100])
            }
            let speed = rows.first { $0.id == "thermal.cpu.speed" }
            let scheduler = rows.first { $0.id == "thermal.cpu.scheduler" }
            XCTAssertEqual(speed?.detail.contains("coincided"), overlap)
            XCTAssertEqual(scheduler?.detail.contains("coincided"), false)
            XCTAssertEqual(rows.first { $0.id == "thermal.cpu" }?.samples, [0, overlap ? 1 : 0, 1])
            XCTAssertFalse(rows.contains { $0.status == .failed })
        }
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

    func testDischargeDoesNotExtrapolateAfterDisplaySleep() {
        var battery = BenchFixture.battery
        battery.displayAwake = false
        let session = BenchSession(.discharge, context: RunContext(), capture: { battery })
        let results = session.run { try BenchDischarge.run(session, duration: 0.05) }
        let row = results.first { $0.id == "battery.endurance" }
        XCTAssertEqual(row?.status, .inconclusive)
        XCTAssertTrue(row?.detail.contains("display") == true)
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
        let plateau = readings.enumerated().map { index, sample in
            BenchBatteryReading(seconds: sample.seconds, percent: 80 - Double(min(index, 4)), watts: nil)
        }
        XCTAssertNil(BenchEndurance(samples: plateau, stable: true))
        var gap = readings
        gap.removeSubrange(20...26)
        XCTAssertNil(BenchEndurance(samples: gap, stable: true))
        var rise = readings
        rise[70] = BenchBatteryReading(seconds: 350, percent: 80, watts: nil)
        XCTAssertNil(BenchEndurance(samples: rise, stable: true))
    }
}
