import XCTest
@testable import MacCheckCore

final class BenchReferenceTests: XCTestCase {
    /// Synthetic records exercise matching only. No reference values are shipped from this fixture.
    private func context(replacing key: String? = nil, with value: String = "fixture-other",
                         mode: Mode = .standard) -> RunContext {
        var fields = [
            "hardware.identifier": "fixture-model", "hardware.chip": "fixture-chip",
            "hardware.architecture": "arm64", "hardware.cpu": "8", "hardware.performance": "4",
            "hardware.efficiency": "4", "hardware.gpu": "8", "hardware.memory": "16 GB",
            "storage.capacity": "500 GB", "hardware.cooling": "Active",
            "hardware.os": "fixture-version", "hardware.build": "fixture-build"
        ]
        if let key { fields[key] = value }
        return RunContext(mode: mode, prior: fields.map { Finding($0.key, .hardware, $0.key, $0.value) })
    }

    private func configuration(_ context: RunContext? = nil, power: BenchSnapshot = BenchFixture.normal,
                               idle: Double = 10, gpu: String = "fixture-GPU") throws -> BenchConfiguration {
        try XCTUnwrap(BenchConfiguration(context: context ?? self.context(), initial: power,
                                          backgroundCPU: idle, selectedGPU: gpu))
    }

    private func record(sampleSize: Int = 30) throws -> BenchReference {
        try BenchReference(configuration: configuration(), metric: "fixture.metric", unit: "fixture/s",
                           machines: sampleSize, median: 100, tenthPercentile: 70,
                           source: XCTUnwrap(URL(string: "https://example.invalid/fixture")))
    }

    private func compare(_ database: BenchDatabase, _ machine: BenchConfiguration?,
                         metric: String = "fixture.metric", observed: Double = 80,
                         stable: Bool = true, optimized: Bool = true) -> Finding {
        database.comparison(for: metric, area: .cpu, title: "Fixture", unit: "fixture/s", observed: observed,
                            configuration: machine, stable: stable, optimized: optimized)
    }

    func testNoMatchingEvidenceMeansNoComparison() throws {
        let machine = try configuration()
        XCTAssertEqual(compare(.bundled, machine).status, .inconclusive)
        let database = try BenchDatabase(records: [record()])
        XCTAssertEqual(compare(database, nil).status, .inconclusive)
        XCTAssertEqual(compare(database, machine, metric: "unrelated").status, .inconclusive)
        XCTAssertEqual(compare(database, machine, stable: false).status, .inconclusive)
        XCTAssertEqual(compare(database, machine, optimized: false).status, .inconclusive)
        XCTAssertEqual(compare(database, machine, observed: .nan).status, .inconclusive)
        XCTAssertEqual(compare(database, try configuration(idle: 71)).status, .inconclusive)
        XCTAssertEqual(compare(database, try configuration(power: BenchFixture.battery)).status, .inconclusive)
        XCTAssertEqual(compare(database, try configuration(gpu: "fixture-GPU-2")).status, .inconclusive)
        XCTAssertEqual(compare(database, try configuration(context(mode: .forensic))).status, .inconclusive)
        XCTAssertEqual(compare(try BenchDatabase(records: [record(sampleSize: 19)]), machine).status, .inconclusive)
        XCTAssertEqual(compare(try BenchDatabase(records: [record(), record()]), machine).status, .inconclusive)
    }

    func testEveryHardwareAndBuildDimensionMustMatch() throws {
        let database = try BenchDatabase(records: [record()])
        for key in context().prior.map(\.id) {
            let machine = BenchConfiguration(context: context(replacing: key), initial: BenchFixture.normal,
                                             backgroundCPU: 10, selectedGPU: "fixture-GPU")
            XCTAssertEqual(compare(database, machine).status, .inconclusive, "Mismatched \(key) ignored")
        }
        XCTAssertNil(BenchConfiguration(context: RunContext(), initial: BenchFixture.normal,
                                        backgroundCPU: 1, selectedGPU: nil))
        XCTAssertNil(BenchConfiguration(context: context(), initial: BenchSnapshot(),
                                        backgroundCPU: 1, selectedGPU: nil))
    }

    func testNamedAppleCPUClustersMustAccountForAllCores() throws {
        let withSuper = context().prior.filter { $0.id != "hardware.efficiency" } +
            [Finding("hardware.super", .hardware, "Fixture super cores", "4")]
        let resolved = try configuration(RunContext(prior: withSuper))
        XCTAssertEqual(resolved.superCores, "4")
        XCTAssertEqual(resolved.efficiencyCores, "0")
        let missing = RunContext(prior: context().prior.filter { $0.id != "hardware.performance" })
        XCTAssertNil(BenchConfiguration(context: missing, initial: BenchFixture.normal, backgroundCPU: 5, selectedGPU: nil))
    }

    func testEquivalentSyntheticFixtureFlagsLowThroughputOnlyAsWarning() throws {
        let machine = try configuration()
        let database = try BenchDatabase(records: [record()])
        let slow = compare(database, machine, observed: 69)
        XCTAssertEqual(slow.status, .warning)
        XCTAssertFalse(slow.critical)
        XCTAssertEqual(compare(database, machine, observed: 70).status, .info)
        let record = try record()
        let data = try JSONEncoder().encode(record)
        let decoded = try JSONDecoder().decode(BenchReference.self, from: data)
        XCTAssertEqual(decoded.configuration, machine)
        XCTAssertEqual(decoded.configuration.benchmarkVersion, BenchmarkEngine.version)
    }

    func testMatchingUnknownStorageModelsAndMemorySizesIsInsufficient() throws {
        let machine = try configuration()
        let database = try BenchDatabase(records: [record()])
        for area in [Area.storage, .memory] {
            let result = database.comparison(for: "fixture.metric", area: area, title: "Fixture", unit: "fixture/s",
                                             observed: 80, configuration: machine, stable: true, optimized: true)
            XCTAssertEqual(result.status, .inconclusive)
        }
    }

    func testTrendPolicyDoesNotBlameExpectedPowerSavingOrFanlessCooling() throws {
        let decline = try XCTUnwrap(BenchSeries([100, 100, 90, 90, 77, 79]))
        func warning(_ snapshot: BenchSnapshot, activity: Double? = 10, cooling: String = "Active",
                     changed: Bool = false) -> Bool {
            decline.unexplainedDecline(initial: snapshot, backgroundCPU: activity, cooling: cooling, changed: changed)
        }
        XCTAssertTrue(warning(BenchFixture.normal))
        XCTAssertFalse(warning(BenchFixture.battery))
        XCTAssertFalse(warning(BenchFixture.normal, activity: 21))
        XCTAssertFalse(warning(BenchFixture.normal, activity: nil))
        XCTAssertFalse(warning(BenchFixture.normal, cooling: "Fanless"))
        XCTAssertFalse(warning(BenchFixture.normal, changed: true))
        var saving = BenchFixture.normal
        saving.lowPower = true
        XCTAssertFalse(warning(saving))
        var limited = BenchFixture.normal
        limited.limits = BenchCPULimits(["CPU_Speed_Limit": 70])
        XCTAssertFalse(warning(limited))
        var warm = BenchFixture.normal
        warm.thermal = .fair
        XCTAssertFalse(warning(warm))
        XCTAssertFalse(try XCTUnwrap(BenchSeries([100, 90, 80])).hasSustainedDecline)
    }

    func testMedianChangeAndNoise() throws {
        XCTAssertNil(BenchSeries([]))
        XCTAssertNil(BenchSeries([0]))
        XCTAssertNil(BenchSeries([1, -1]))
        XCTAssertNil(BenchSeries([.nan]))
        XCTAssertNil(BenchSeries([.infinity]))
        let single = try XCTUnwrap(BenchSeries([1]))
        XCTAssertNil(single.change)
        XCTAssertEqual(single.variability, 0)
        let measurements = try XCTUnwrap(BenchSeries([100, 100, 85, 95, 80, 80]))
        XCTAssertEqual(measurements.median, 90)
        XCTAssertEqual(measurements.change, -20)
        XCTAssertGreaterThan(measurements.variability, 0)
        XCTAssertEqual(BenchFormat.number(12.5, 2), "12.50")
    }
}
