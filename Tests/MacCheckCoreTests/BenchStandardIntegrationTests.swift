#if os(macOS)
import XCTest
@testable import MacCheckCore

/// Opt-in only. Run the public plan with actual power and thermal state.
/// Extended runner checks omit unplugged discharge and all optional sensor reads.
/// Logs fixed identifiers and completion counts only. Never log Finding values or raw diagnostics.
final class BenchStandardIntegrationTests: XCTestCase {
    private let required: [Check: (verification: String, rates: [String])] = [
        .cpu: ("cpu.validation", ["cpu.single", "cpu.multi"]),
        .gpu: ("gpu.validation", ["gpu.compute", "gpu.render"]),
        .memory: ("memory.patterns", ["memory.bandwidth"]),
        .storageSpeed: ("storage.validation", ["storage.sequentialRead", "storage.sequentialWrite",
                                              "storage.randomRead", "storage.randomWrite"])
    ]

    /// The only field identifiers emitted into public CI logs.
    private let optionalSignals: Set<String> = [
        "battery.presence", "battery.condition", "battery.health", "battery.cycles",
        "storage.capacity", "storage.smart", "storage.wear", "thermal.sensor.cpu",
        "thermal.sensor.gpu", "thermal.fans", "thermal.smc", "thermal.smc.cpu",
        "thermal.smc.gpu", "thermal.smc.fans", "thermal.cpu.limits", "thermal.gpu.limits",
        "cpu.frequency", "gpu.utilization", "memory.pressure", "memory.swap", "memory.available"
    ]

    func testStandardWithLiveMacSignals() throws {
        let environment = ProcessInfo.processInfo.environment
        let extended = environment["MACCHECK_EXTENDED_INTEGRATION"] == "1"
        guard extended || environment["MACCHECK_STANDARD_INTEGRATION"] == "1" else {
            throw XCTSkip("Live workloads require explicit opt-in and permission.")
        }
        let mode: Mode = extended ? .forensic : .standard
        var selection = mode.checks.subtracting([.discharge, .filesystem, .sensors])
        if !extended && environment["MACCHECK_SMC_INTEGRATION"] == "1" { selection.insert(.sensors) }
        let plan = ScanPlan(mode: mode, selection: selection)
        guard !plan.checks.contains(.discharge), !plan.checks.contains(.filesystem),
              !extended || !plan.checks.contains(.sensors),
              plan.writesMiB == (extended ? 476 : 204) else {
            XCTFail("Refusing an unexpected runner inspection plan.")
            return
        }
        print("MacCheck integration | profile | \(mode.rawValue) | discharge omitted | \(plan.writesMiB) MiB write cap")
        var observations = [Finding]()
        var executed = [String]()
        var verified = [String]()
        var unavailable = [String]()
        defer {
            print("MacCheck integration | completed probes and attempts | \(executed.joined(separator: ", "))")
            print("MacCheck integration | verified workloads | \(verified.joined(separator: ", "))")
            print("MacCheck integration | unavailable or incomplete workloads | \(unavailable.joined(separator: ", "))")
        }

        for check in plan.checks {
            guard !ScanPlan.shouldStop(after: observations) else {
                throw XCTSkip("Safety cutoff before \(check.rawValue). Remaining workloads were not executed.")
            }
            let context = RunContext(mode: mode, prior: observations)
            let start = ProcessInfo.processInfo.systemUptime
            let rows = autoreleasepool { ScanPlan.run(check, context: context) }
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            observations.append(contentsOf: rows)
            executed.append(check.rawValue)
            let unsupported = rows.filter { $0.status == .unsupported }.count
            let inconclusive = rows.filter { $0.status == .inconclusive }.count
            let missing = rows.filter {
                optionalSignals.contains($0.id) && ($0.status == .unsupported || $0.status == .inconclusive)
            }.map(\.id).sorted()
            let timing = String(format: "%.1f s", elapsed)
            print("MacCheck integration | \(check.rawValue) | \(timing) | \(rows.count) results | \(unsupported) unsupported | \(inconclusive) inconclusive")
            if !missing.isEmpty { print("MacCheck integration | missing signals | \(missing.joined(separator: ", "))") }
            XCTAssertFalse(rows.isEmpty, "No observations for \(check.rawValue).")
            if check.isWorkload && rows.contains(where: { $0.status == .failed }) {
                XCTFail("Verification failed for \(check.rawValue). Stop testing and investigate.")
                return
            }
            if ScanPlan.shouldStop(after: rows) {
                throw XCTSkip("Safety stop during \(check.rawValue). Remaining work was withheld.")
            }
            guard let expected = required[check] else { continue }
            if let stop = rows.first(where: { $0.id == "\(check.rawValue).stop" }) {
                XCTAssertTrue([Status.unsupported, .inconclusive].contains(stop.status))
                unavailable.append(check.rawValue)
                print("MacCheck integration | \(check.rawValue) | \(stop.status.rawValue)")
                continue
            }
            guard rows.contains(where: { $0.id == expected.verification && $0.status == .passed }) else {
                XCTFail("Missing data verification for \(check.rawValue).")
                return
            }
            for id in expected.rates {
                let row = try XCTUnwrap(rows.first { $0.id == id }, "Missing \(id)")
                XCTAssertFalse(row.samples.isEmpty, "No samples for \(id)")
                XCTAssertTrue(row.samples.allSatisfy { $0.isFinite && $0 > 0 }, "Invalid sample in \(id)")
                if check == .storageSpeed { XCTAssertEqual(row.samples.count, extended ? 7 : 3) }
            }
            if check != .storageSpeed {
                XCTAssertGreaterThanOrEqual(elapsed, check.estimate(mode) - 1,
                                            "Workload ended before the expected duration.")
            }
            verified.append(check.rawValue)
        }
        XCTAssertEqual(Set(observations.map(\.id)).count, observations.count, "Duplicate observation IDs.")
        XCTAssertTrue(verified.contains(Check.cpu.rawValue), "Expected a verified CPU workload on this Mac.")
    }
}
#endif
