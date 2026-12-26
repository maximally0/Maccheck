import Foundation
import XCTest
@testable import MacCheckCore
#if os(macOS)
import Carbon.HIToolbox
#endif

final class PhysicalTests: XCTestCase {
    func testCompactKeyboardMapsCoverRegionalAndModifierKeys() {
        let common: Set<UInt16> = [
            53, 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,
            54, 55, 56, 57, 58, 59, 60, 61, 63, 123, 124, 125, 126
        ]
        for layout in PhysicalKeyboardLayout.allCases {
            let keys = layout.rows.flatMap { $0 }
            let codes = Set(keys.map(\.id))
            XCTAssertEqual(layout.rows.count, 6)
            XCTAssertEqual(keys.count, codes.count, "Each physical position should light independently")
            XCTAssertTrue(keys.allSatisfy { !$0.name.isEmpty && $0.units > 0 })
            XCTAssertTrue(common.isSubset(of: codes))
            XCTAssertEqual(layout.rows[0].map(\.name), ["esc"] + (1...12).map { "F\($0)" })
            XCTAssertEqual(codes.contains(10), layout == .iso)
            for code: UInt16 in [93, 94, 102, 104] {
                XCTAssertEqual(codes.contains(code), layout == .jis)
            }
        }
    }

    #if os(macOS)
    func testHardwarePositionCodesMatchAppleSDK() {
        let functions = [kVK_Escape, kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
                         kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
        for layout in PhysicalKeyboardLayout.allCases {
            XCTAssertEqual(layout.rows[0].map { Int($0.id) }, functions.map { Int($0) })
            let keys = layout.rows.flatMap { $0 }
            let required = [kVK_Command, kVK_Option, kVK_RightOption, kVK_Shift, kVK_RightShift,
                            kVK_Function, kVK_Control, kVK_CapsLock, kVK_LeftArrow, kVK_Space]
            for code in required {
                XCTAssertTrue(keys.contains { Int($0.id) == Int(code) })
            }
        }
        let iso = PhysicalKeyboardLayout.iso.rows.flatMap { $0 }.map { Int($0.id) }
        let jis = PhysicalKeyboardLayout.jis.rows.flatMap { $0 }.map { Int($0.id) }
        XCTAssertTrue(iso.contains(Int(kVK_ISO_Section)))
        for code in [kVK_JIS_Yen, kVK_JIS_Underscore, kVK_JIS_Eisu, kVK_JIS_Kana] {
            XCTAssertTrue(jis.contains(Int(code)))
        }
    }
    #endif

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

    func testEachRequiredCheckMustBeWitnessedToClearOwnership() {
        let required = ManualCatalog.items.filter(\.required)
        var fixture = Inspection()
        for item in required { fixture.manual[item.id] = .init(status: .passed) }
        XCTAssertTrue(fixture.assessment().outstandingOwnership.isEmpty)
        XCTAssertNil(fixture.assessment().score, "Manual checks alone cannot support a score")
        for item in required {
            for status in [Status.untested, .skipped, .inconclusive, .failed] {
                fixture.manual[item.id] = .init(status: status)
                let assessment = fixture.assessment()
                XCTAssertEqual(assessment.outstandingOwnership, [item.title])
                XCTAssertEqual(assessment.critical.isEmpty, status != .failed)
                XCTAssertNil(assessment.score)
            }
            fixture.manual[item.id] = .init(status: .passed)
        }
    }

    func testManualEvidenceCannotBecomeAnAutomaticPassAfterRestart() throws {
        var fixture = Inspection()
        fixture.codes = "adp000, ndr007, vdh005, zzz999"
        fixture.manual["click"] = .init(status: .passed, notes: "Personal text omitted")
        fixture.manual["camera"] = .init(status: .skipped)
        fixture.manual["wifi"] = .init(status: .inconclusive)
        let report = Report(fixture)
        let reopened = try Report.reopen(Report.encode(report))
        let results = reopened.findings()
        XCTAssertTrue(reopened.resumed)
        XCTAssertEqual(reopened.codes, "ADP000 NDR007 VDH005 ZZZ999")
        XCTAssertEqual(reopened.manual["click"]?.notes, "")
        XCTAssertEqual(results.first { $0.id == "manual.click" }?.status, .manual)
        XCTAssertEqual(results.first { $0.id == "manual.camera" }?.status, .skipped)
        XCTAssertEqual(results.first { $0.id == "manual.wifi" }?.status, .inconclusive)
        XCTAssertTrue(results.allSatisfy { $0.status != .passed })
        XCTAssertTrue(results.contains { $0.id == "apple.VDH005" && $0.critical })
        XCTAssertFalse(reopened.assessment().critical.isEmpty)
    }

    func testRejectsFreeTextAndOverlongCodes() {
        let codes = ManualCatalog.interpret("ADP000 <script>bad</script> me@example.net NNN１２３ Aß001 " + String(repeating: "x", count: 1_000))
        XCTAssertEqual(codes.map(\.id), ["apple.ADP000", "apple.invalid"])
        XCTAssertFalse(String(describing: codes).contains("script>"))
        XCTAssertFalse(String(describing: codes).contains("@example"))
    }

    func testImmediateStopForUnsafeBatteryOrMoisture() {
        XCTAssertFalse(ManualCatalog.unsafeToRun(responses: [:], codes: "PPT021"))
        XCTAssertFalse(ManualCatalog.unsafeToRun(responses: [:], codes: "PPT0057"))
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

    func testMicrophoneActivityUsesBoundedRMSAcrossNativeFormats() throws {
        let samples: [(MicrophoneMeter.Encoding, [UInt8])] = [
            (.signed16, [0, 0x40, 0, 0xC0]),
            (.signed24, [0, 0, 0x40, 0, 0, 0xC0]),
            (.signed32, [0, 0, 0, 0x40, 0, 0, 0, 0xC0]),
            (.float32, [0, 0, 0, 0x3F, 0, 0, 0, 0xBF])
        ]
        let halfScale = try XCTUnwrap(MicrophoneMeter.level(decibels: 20 * log10(0.5)))
        for (format, bytes) in samples {
            let value = try XCTUnwrap(bytes.withUnsafeBytes { MicrophoneMeter.level($0, encoding: format) })
            XCTAssertEqual(value, halfScale, accuracy: 0.000001)
            let incomplete = Array(bytes.dropLast())
            XCTAssertNil(incomplete.withUnsafeBytes { MicrophoneMeter.level($0, encoding: format) })
            let zero = [UInt8](repeating: 0, count: format.width)
            XCTAssertEqual(zero.withUnsafeBytes { MicrophoneMeter.level($0, encoding: format) }, 0)
        }
        XCTAssertEqual(MicrophoneMeter.level(decibels: -.infinity), 0)
        XCTAssertEqual(MicrophoneMeter.level(decibels: -70), 0)
        XCTAssertEqual(MicrophoneMeter.level(decibels: 12), 1)
        XCTAssertNil(MicrophoneMeter.level(decibels: .nan))
        let invalid: [Float] = [.nan, 0]
        XCTAssertNil(invalid.withUnsafeBytes { MicrophoneMeter.level($0, encoding: .float32) })
        let bounded = [Float](repeating: 0, count: 2_048) + [1]
        XCTAssertEqual(bounded.withUnsafeBytes { MicrophoneMeter.level($0, encoding: .float32) }, 0)
    }
}
