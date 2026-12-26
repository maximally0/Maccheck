import XCTest
@testable import MacCheckCore

/// Synthetic controller replies only. No driver access, even on macOS.
final class ProbeSensorTests: XCTestCase {
    private func metadata(_ type: String, _ count: UInt8) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: 80)
        packet[28] = count
        packet.replaceSubrange(32...35, with: type.utf8.reversed())
        return packet
    }

    private func response(_ bytes: [UInt8]) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: 80)
        packet.replaceSubrange(48..<(48 + bytes.count), with: bytes)
        return packet
    }

    func testLayoutAndFixedReadOperations() throws {
        let query = SensorChannel.TC0D.metadataRequest
        XCTAssertEqual(query.count, 80)
        XCTAssertEqual(Array(query.prefix(4)), Array("D0CT".utf8))
        XCTAssertEqual(query[42], 9)
        XCTAssertEqual(query.filter { $0 != 0 }.count, 5)
        let read = try XCTUnwrap(SensorChannel.TC0D.valueRequest(for: metadata("sp78", 2)))
        XCTAssertEqual(read.count, 80)
        XCTAssertEqual(read[28], 2)
        XCTAssertEqual(read[42], 5)
        XCTAssertEqual(read.filter { $0 != 0 }.count, 6)
        XCTAssertTrue(read[48...].allSatisfy { $0 == 0 })
    }

    func testSupportedEncodingsAndZeroFan() {
        let temp = SensorChannel.TC0D.decode(metadata: metadata("sp78", 2), response: response([50, 128]))
        XCTAssertEqual(temp, 50.5)
        let fan = SensorChannel.F1Ac.decode(metadata: metadata("fpe2", 2), response: response([0x1F, 0x42]))
        XCTAssertEqual(fan, 2000.5)
        let count = SensorChannel.FNum.decode(metadata: metadata("ui8 ", 1), response: response([2]))
        XCTAssertEqual(count, 2)
        let rpm = SensorChannel.F0Ac.decode(metadata: metadata("flt ", 4), response: response([0, 0, 0, 0]))
        XCTAssertEqual(rpm, 0)
        let celsius = SensorChannel.Te05.decode(metadata: metadata("flt ", 4), response: response([0, 0, 0x48, 0x42]))
        XCTAssertEqual(celsius, 50)
    }

    func testInvalidLengthsTypesStatusesAndValuesAreUnavailable() {
        let channel = SensorChannel.Tp01
        let good = metadata("flt ", 4)
        for input in [[], Array(good.dropFirst()), good + [0], metadata("test", 4), metadata("sp78", 4),
                      metadata("flt ", 0), metadata("flt ", 255), metadata("fpe2", 2)] {
            XCTAssertNil(channel.valueRequest(for: input))
        }
        for offset in [29, 30, 31, 40, 41] {
            var bad = good
            bad[offset] = 0x84
            XCTAssertNil(channel.valueRequest(for: bad))
        }
        for offset in [40, 41] {
            var bad = response([0, 0, 0x48, 0x42])
            bad[offset] = 0x84
            XCTAssertNil(channel.decode(metadata: good, response: bad))
        }
        XCTAssertNil(channel.decode(metadata: good, response: []))
        XCTAssertNil(channel.decode(metadata: good, response: response([0, 0, 0xC0, 0x7F]))) // NaN
        XCTAssertNil(channel.decode(metadata: good, response: response([0, 0, 0x80, 0x7F]))) // infinity
        XCTAssertNil(channel.decode(metadata: metadata("sp78", 2), response: response([0xFF, 0x80])))
        XCTAssertNil(channel.decode(metadata: metadata("sp78", 2), response: response([0, 0])))
        XCTAssertNil(SensorChannel.FNum.valueRequest(for: good))
        XCTAssertNil(SensorChannel.FNum.decode(metadata: metadata("ui8 ", 1), response: response([3])))
        XCTAssertNil(SensorChannel.F0Ac.valueRequest(for: metadata("sp78", 2)))
        XCTAssertNil(SensorChannel.F0Ac.decode(metadata: metadata("fpe2", 2), response: response([0xFF, 0xFF])))
    }

    func testOnlyKnownNotebookAndChipPairsHaveChannelMaps() throws {
        XCTAssertNil(ExtraSensorProbe(model: "VirtualMac2,1", chip: "Apple M1"))
        XCTAssertNil(ExtraSensorProbe(model: "Mac17,5", chip: "Apple M5"))
        XCTAssertNil(ExtraSensorProbe(model: "Mac16,1", chip: "Apple M4 Max"))
        XCTAssertNil(ExtraSensorProbe(model: "MacBookPro17,1", chip: nil))
        XCTAssertNil(ExtraSensorProbe(model: "MacBookAir8,1", chip: "Apple M1"))
        let cases = [("MacBookPro16,2", "Intel(R) Core(TM) i5"), ("MacBookAir10,1", "Apple M1"),
                     ("Mac14,7", "Apple M2"), ("Mac15,3", "Apple M3"), ("Mac16,7", "Apple M4 Max"),
                     ("Mac17,2", "Apple M5"), ("Mac18,1", "Apple M6"), ("Mac17,5", "Apple A18 Pro")]
        for (model, chip) in cases {
            let plan = try XCTUnwrap(ExtraSensorProbe(model: model, chip: chip))
            var requested = [SensorChannel]()
            let noReadings = plan.findings { key in requested.append(key); return nil }
            XCTAssertEqual(requested, plan.cpu + plan.gpu + (plan.activeCooling ? [.FNum] : []))
            XCTAssertTrue(requested.allSatisfy { $0.rawValue.utf8.count == 4 })
            XCTAssertEqual(noReadings.count, plan.activeCooling ? 3 : 2)
            XCTAssertTrue(noReadings.allSatisfy { $0.status == .unsupported && $0.samples.isEmpty && $0.confidence == .low })
            XCTAssertFalse(ExtraSensorProbe.canRepeat(noReadings))
        }
    }

    func testFanCountGatesAndNoFanlessReads() throws {
        for n in [0.0, 1, 2, 3, 1.25, Double.nan] {
            let active = try XCTUnwrap(ExtraSensorProbe(model: "MacBookPro17,1", chip: "Apple M1"))
            var called = [SensorChannel]()
            let rows = active.findings { key in
                called.append(key)
                if key == .FNum { return n }
                if key == .F0Ac { return 0 }
                if key == .F1Ac { return 1900 }
                return nil
            }
            XCTAssertEqual(called.contains(.F0Ac), n == 1 || n == 2)
            XCTAssertEqual(called.contains(.F1Ac), n == 2)
            XCTAssertEqual(rows.last?.samples, n == 2 ? [0, 1900] : n == 1 ? [0] : [])
        }
        let air = try XCTUnwrap(ExtraSensorProbe(model: "Mac16,13", chip: "Apple M4"))
        var called = [SensorChannel]()
        _ = air.findings { key in called.append(key); return 1 }
        XCTAssertEqual(called, air.cpu + air.gpu)
    }

    func testOptInRateLimitAndSafetyThreshold() throws {
        for mode in Mode.allCases {
            XCTAssertFalse(ScanPlan(mode: mode, selection: mode.checks).checks.contains(.sensors))
        }
        let plan = ScanPlan(mode: .standard, selection: [.sensors])
        XCTAssertTrue(plan.checks.contains(.hardware))
        XCTAssertTrue(plan.checks.contains(.thermal))
        XCTAssertTrue(plan.safetyText.contains("SMC"))
        XCTAssertFalse(ExtraSensorProbe.canRepeat([]))
        XCTAssertFalse(ExtraSensorProbe.canRepeat([Finding("thermal.smc.cpu", .thermal, "Fixture", "50", samples: [50])]))
        let probe = try XCTUnwrap(ExtraSensorProbe(model: "Mac14,2", chip: "Apple M2"))
        let safe = probe.findings { key in key == .Tp01 ? 50.75 : nil }
        XCTAssertTrue(ExtraSensorProbe.canRepeat(safe))
        XCTAssertFalse(ScanPlan.shouldStop(after: safe))
        XCTAssertEqual(safe.first?.samples, [50.75])
        XCTAssertTrue(safe.allSatisfy { $0.confidence == .low && $0.status != .passed })
        let hot = probe.findings { key in key == .Tg0f ? 105 : nil }
        XCTAssertTrue(ScanPlan.shouldStop(after: hot))
        XCTAssertFalse(ExtraSensorProbe.canRepeat(hot))
        let gate = SensorReadGate()
        XCTAssertTrue(gate.claim(at: 100))
        XCTAssertFalse(gate.claim(at: 101))
        XCTAssertFalse(gate.claim(at: 104.99))
        XCTAssertTrue(gate.claim(at: 105))
        XCTAssertFalse(gate.claim(at: .infinity))
        XCTAssertTrue(gate.claim(at: 110))
    }
}
