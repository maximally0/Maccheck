import Foundation
import XCTest
@testable import MacCheckCore

final class PhysicalTests: XCTestCase {
    func testCatalogMembershipAndUniqueIDs() {
        let items = ManualCatalog.items
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        for group in ManualGroup.allCases {
            XCTAssertTrue(items.contains { $0.group == group }, group.rawValue)
        }
        for item in items {
            XCTAssertFalse(item.title.isEmpty)
            XCTAssertFalse(item.instructions.isEmpty)
            if item.required {
                XCTAssertEqual(item.section, .ownership)
                XCTAssertTrue(item.critical)
            }
        }
        let gates = Set(items.filter(\.required).map(\.id))
        XCTAssertTrue(gates.isSuperset(of: ["seller", "invoice", "serial", "find-my", "account", "reset", "activation", "remote-management", "release"]))
    }

    func testEveryDocumentedCodeRoundTrips() throws {
        XCTAssertEqual(ManualCatalog.codeIndex.count, 128)
        for (code, info) in ManualCatalog.codeIndex {
            let f = try XCTUnwrap(ManualCatalog.interpret(code.lowercased()).first)
            XCTAssertEqual(f.id, "apple.\(code)")
            XCTAssertEqual(f.status, info.status)
            XCTAssertTrue(f.source.contains(ManualCatalog.appleCodeURL))
            XCTAssertFalse(f.detail.isEmpty)
            XCTAssertNotEqual(f.status, .passed, "Manual observations cannot become automatic passes")
            if info.critical { XCTAssertEqual(f.status, .failed) }
        }
    }

    func testCodeGapsAreNeverExtrapolated() {
        for code in ["NDC002", "PPM017", "CNW002", "PPP019", "BMT002", "NDR002", "ZZZ123"] {
            XCTAssertEqual(ManualCatalog.interpret(code).first?.status, .inconclusive, code)
        }
        XCTAssertTrue(ManualCatalog.interpret(" ,  \n ").isEmpty)
        let codes = ManualCatalog.interpret(" adp000, PPP017\nPPM016 ; adp000 CNW008")
        XCTAssertEqual(codes.map(\.id), ["apple.ADP000", "apple.PPP017", "apple.PPM016", "apple.CNW008"])
        XCTAssertEqual(codes.map(\.status), [.manual, .inconclusive, .failed, .inconclusive])
        XCTAssertEqual(codes.map(\.critical), [false, false, true, false])
        XCTAssertEqual(codes[2].area, .memory)
    }

    func testRejectsFreeTextAndOverlongCodes() {
        let codes = ManualCatalog.interpret("ADP000 <script>bad</script> me@example.net NNN１２３ Aß001 " + String(repeating: "x", count: 1_000))
        XCTAssertEqual(codes.map(\.id), ["apple.ADP000", "apple.invalid"])
        XCTAssertFalse(String(describing: codes).contains("script>"))
        XCTAssertFalse(String(describing: codes).contains("@example"))
    }

    func testImmediateStopForUnsafeBatteryOrMoisture() {
        XCTAssertFalse(ManualCatalog.unsafeToRun(responses: [:], codes: "PPT021"))
        XCTAssertFalse(ManualCatalog.unsafeToRun(responses: ["wet": .init(status: .passed)], codes: ""))
        for key in ["wet", "swelling"] {
            XCTAssertTrue(ManualCatalog.unsafeToRun(responses: [key: .init(status: .failed)], codes: ""))
        }
        let pasted = String(repeating: " ", count: 600) + " (ppt005) "
        XCTAssertTrue(ManualCatalog.unsafeToRun(responses: [:], codes: pasted))
        XCTAssertTrue(ManualCatalog.interpret(pasted).contains { $0.id == "apple.PPT005" && $0.critical })
    }

    func testStereoSweepIsBriefBoundedAndIsolated() {
        for channel in SpeakerChannel.allCases {
            let bytes = channel.wave()
            XCTAssertEqual(bytes.count, 44 + 44_100 * 4)
            XCTAssertEqual(String(decoding: bytes.prefix(4), as: UTF8.self), "RIFF")
            XCTAssertEqual(String(decoding: bytes[8..<12], as: UTF8.self), "WAVE")
            XCTAssertEqual(bytes[22], 2)
            XCTAssertEqual(bytes[34], 16)
            var maximum = 0
            var silentLeak = 0
            for offset in stride(from: 44, to: bytes.count, by: 4) {
                let signal = channel == .left ? offset : offset + 2
                let silent = channel == .right ? offset : offset + 2
                let sample = Int16(bitPattern: UInt16(bytes[signal]) | UInt16(bytes[signal + 1]) << 8)
                maximum = max(maximum, abs(Int(sample)))
                silentLeak += Int(bytes[silent]) + Int(bytes[silent + 1])
            }
            XCTAssertEqual(silentLeak, 0)
            XCTAssertTrue((4_700...4_800).contains(maximum))
        }
    }
}
