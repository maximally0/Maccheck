import Foundation
import XCTest
import ZIPFoundation
@testable import MacCheckCore

final class ReportTests: XCTestCase {
    /// Deliberately synthetic. These values are never loaded by the application.
    private func fixture() -> Inspection {
        var sample = Inspection()
        sample.started = Date(timeIntervalSince1970: 1_800_000_000)
        sample.mode = .standard
        sample.phase = .completed
        sample.selected = Check.allCases.filter(Mode.standard.checks.contains)
        sample.completed = sample.selected
        sample.measurements = [
            Finding("hardware.identifier", .hardware, "Model ID", "Mac15,12"),
            Finding("hardware.model", .hardware, "Model", "MacBook Air (13-inch, M3, 2024)"),
            Finding("hardware.chip", .hardware, "Processor", "Apple M3"),
            Finding("hardware.serial", .hardware, "Serial", "FIXTURE04566", sensitive: true),
            Finding("hardware.cpu", .hardware, "CPU cores", "8"),
            Finding("hardware.gpu", .hardware, "GPU cores", "10"),
            Finding("hardware.memory", .hardware, "Unified memory", "16 GB"),
            Finding("security.mdm", .security, "MDM", "None reported"),
            Finding("security.ade", .security, "Enrollment", "None reported"),
            Finding("security.activation", .security, "Activation Lock", "Reported disabled"),
            Finding("battery.health", .battery, "Maximum capacity", "89%"),
            Finding("battery.condition", .battery, "Condition", "Normal", status: .passed),
            Finding("battery.cycles", .battery, "Cycles", "251"),
            Finding("storage.capacity", .storage, "Disk", "500.3 GB"),
            Finding("storage.validation", .storage, "Readback", "Verified", status: .passed),
            Finding("cpu.validation", .cpu, "CPU verification", "Verified", status: .passed),
            Finding("cpu.single", .cpu, "Synthetic workload", "Fixture only", samples: [1, 3, 2]),
            Finding("gpu.validation", .gpu, "GPU verification", "Verified", status: .passed),
            Finding("memory.patterns", .memory, "Patterns", "Verified", status: .passed),
            Finding("thermal.cpu", .thermal, "CPU pressure", "Nominal", status: .passed),
            Finding("thermal.gpu", .thermal, "GPU pressure", "Nominal", status: .passed)
        ]
        for key in ["sequentialRead", "sequentialWrite", "randomRead", "randomWrite"] {
            sample.measurements.append(Finding("storage.\(key)", .storage, key, "Fixture only"))
        }
        sample.seller.chip = "M3"
        sample.seller.country = "India"
        sample.seller.city = "Pune"
        sample.seller.storageGB = "512"
        sample.seller.memoryGB = "16"
        sample.seller.model = "MacBook Air 13 2024"
        sample.seller.cpuCores = "8"
        sample.seller.gpuCores = "10"
        sample.seller.price = "1,00,000"
        sample.seller.serial = "fixture04566"
        sample.seller.notes = "names go here /Users/PersonalName/documents test@example.net 16:18:23:00:11:12"
        return sample
    }

    private func complete() -> Inspection {
        var session = fixture()
        for item in ManualCatalog.items {
            session.manual[item.id] = ManualResponse(status: .passed)
        }
        session.codes = "ADP000"
        return session
    }

    func testClaimsLearnFromObservedValues() {
        let sample = fixture()
        let observed = sample.seller.discrepancies(sample.measurements)
        XCTAssertEqual(observed.count, 7)
        XCTAssertTrue(observed.allSatisfy { $0.status == .info })
        XCTAssertEqual(sample.seller.asking, "INR 100000")
        var wrong = sample.seller
        wrong.memoryGB = "32"
        wrong.storageGB = "1024"
        wrong.chip = "M3 Max"
        wrong.gpuCores = "8"
        wrong.model = "MacBook Pro"
        wrong.cpuCores = "12"
        let discrepant = wrong.discrepancies(sample.measurements)
        XCTAssertEqual(discrepant.filter { $0.status == .warning }.count, 6)
        XCTAssertTrue(wrong.discrepancies([]).allSatisfy { $0.status == .inconclusive })
    }

    func testAnyCriticalFindingOverridesScore() {
        var session = complete()
        XCTAssertEqual(session.assessment().score, 100)
        session.manual["keys"] = ManualResponse(status: .failed)
        XCTAssertLessThan(session.assessment().score ?? 101, 100)
        session.measurements.removeAll { $0.id == "security.ade" }
        session.measurements.append(Finding("security.ade", .security, "Enrollment", "Yes", status: .failed, critical: true))
        let blocked = session.assessment()
        XCTAssertNil(blocked.score)
        XCTAssertEqual(blocked.decision, "Do not pay")
        XCTAssertFalse(blocked.leverage.contains("Enrollment — Yes"))
    }

    func testMissingLocalSecurityEvidenceOrIdentityContradictionSuppressesScore() {
        var session = complete()
        XCTAssertTrue(session.assessment().missingEvidence.isEmpty)
        session.measurements.removeAll { $0.id == "security.mdm" }
        XCTAssertNil(session.assessment().score)
        XCTAssertTrue(session.assessment().missingEvidence.contains { $0.contains("MDM") })
        session.measurements.append(Finding("security.mdm", .security, "Management", "Unknown", status: .inconclusive))
        XCTAssertNil(session.assessment().score)
        XCTAssertFalse(session.assessment().securityReview.isEmpty)
        session = complete()
        session.seller.memoryGB = "32"
        XCTAssertNil(session.assessment().score)
        XCTAssertTrue(session.assessment().leverage.contains { $0.contains("memory") })
        session = complete()
        session.measurements.append(Finding("hardware.factory", .hardware, "Configuration", "Unlisted", status: .warning))
        XCTAssertNil(session.assessment().score)
    }

    func testNonCriticalSecurityWarningIsNeverNegotiationLeverage() {
        var session = complete()
        session.measurements.append(Finding("security.profiles", .security, "Profiles", "Visible", status: .warning))
        let report = Report(session)
        XCTAssertFalse(report.assessment.securityReview.isEmpty)
        XCTAssertTrue(report.assessment.leverage.isEmpty)
        XCTAssertEqual(report.assessment.decision, "Review security before purchase")
        XCTAssertTrue(report.html.contains("Security checks to review"))
        XCTAssertTrue(report.summary.contains("Profiles"))
        session.manual["camera"] = ManualResponse(status: .skipped)
        XCTAssertTrue(session.assessment().missingEvidence.contains { $0.contains("Sound & video") })
    }

    func testImportedTextDoesNotTrustEditOrRedactedFlag() throws {
        var session = fixture()
        session.measurements.append(Finding("hardware.edited", .hardware, "SSID: PrivateNetwork", "test@private.example",
                                            detail: "/Users/SomePerson/secret", source: "abc\u{202e}def"))
        let reopened = try Report.reopen(Report.encode(Report(session)))
        let results = Report(reopened).markdown
        for leaked in ["PrivateNetwork", "test@", "SomePerson", "\u{202e}"] {
            XCTAssertFalse(results.contains(leaked))
        }
        session.measurements.append(Finding("hardware.edited", .battery, "Duplicate", "Second row"))
        XCTAssertThrowsError(try Report.reopen(Report.encode(Report(session))))
    }

    func testBatteryAndSalesPartComparisons() {
        var sample = fixture()
        sample.seller.orderNumber = "MLY13HN/A"
        sample.seller.batteryCycles = "249"
        sample.seller.batteryHealth = "91%"
        sample.measurements.append(Finding("hardware.number", .hardware, "Model number", "MLY13HN/A"))
        XCTAssertTrue(sample.seller.discrepancies(sample.measurements).allSatisfy { $0.status == .info })
        sample.seller.batteryHealth = "100"
        sample.seller.batteryCycles = "1"
        sample.seller.orderNumber = "MLY13LL/A"
        XCTAssertEqual(sample.seller.discrepancies(sample.measurements).filter { $0.status == .warning }.count, 3)
        sample.seller.orderNumber = "PRIVATE45678"
        XCTAssertTrue(sample.seller.cleaned().orderNumber.isEmpty)
        sample.measurements.removeAll { $0.id == "battery.health" }
        for value in ["89%", "89.2%", "\(Int.min)%"] {
            let raw = Finding("battery.health", .battery, "Full charge ÷ design", value)
            let results = sample.seller.discrepancies(sample.measurements + [raw])
            XCTAssertEqual(results.first { $0.id == "claim.battery.health" }?.status, .inconclusive)
        }
        let malformed = Finding("battery.health", .battery, "Maximum capacity", "\(Int.min)%")
        XCTAssertEqual(sample.seller.discrepancies([malformed]).first { $0.id == "claim.battery.health" }?.status, .inconclusive)
    }

    func testRedactedSerialCannotCreateNewMatchOrErasePriorConflict() throws {
        var sample = fixture()
        sample.measurements.append(Finding("hardware.serialmatch", .security, "Local consistency", "Agree", status: .passed))
        sample.seller.serial = "OTHER456789"
        var reopened = try Report.reopen(Report.encode(Report(sample)))
        reopened.seller.serial = "FIXTURE04566"
        let second = Report(reopened)
        XCTAssertEqual(second.assessment.decision, "Do not pay")
        XCTAssertEqual(second.findings.first { $0.id == "claim.hardware.serial" }?.status, .inconclusive)
        XCTAssertEqual(second.findings.first { $0.id == "hardware.serialmatch" }?.value, "Agree")
        let third = Report(try Report.reopen(Report.encode(second)))
        XCTAssertEqual(Set(third.findings.map(\.id)).count, third.findings.count)
        XCTAssertEqual(third.assessment.decision, "Do not pay")
        XCTAssertNoThrow(try Report.reopen(Report.encode(third)))
    }

    func testNoScoreForInsufficientEvidence() {
        var sample = complete()
        sample.manual.removeValue(forKey: "remote-management")
        XCTAssertNil(sample.assessment().score)
        XCTAssertFalse(sample.assessment().outstandingOwnership.isEmpty)
        XCTAssertNil(Inspection().assessment().score)
        sample = complete()
        sample.phase = .cancelled
        XCTAssertNil(sample.assessment().score)
        sample = complete()
        sample.measurements.removeAll { $0.id == "memory.patterns" }
        XCTAssertNil(sample.assessment().score)
        sample = complete()
        sample.manual["wet"] = ManualResponse(status: .failed)
        XCTAssertTrue(sample.physicalSafetyStop)
        XCTAssertNil(sample.assessment().score)
        sample = complete()
        sample.codes = "PPT005"
        XCTAssertTrue(sample.physicalSafetyStop)
        XCTAssertNil(sample.assessment().score)
    }

    func testEveryReportFileIsRedactedByDefault() throws {
        var session = fixture()
        session.seller.serial = "OTHER1234567"
        session.manual["pixels"] = ManualResponse(status: .failed, notes: "Very private FIXTURE04566")
        let report = Report(session)
        let files = try report.files()
        for name in ["report.html", "report.json", "report.md", "summary.txt", "physical-inspection.json",
                     "seller-information.json", "ai-analysis-prompt.md", "raw-diagnostics/observations.json",
                     "benchmark-results.json"] + Area.allCases.map({ $0.rawValue + ".json" }) {
            XCTAssertNotNil(files[name], name)
        }
        for (path, data) in files {
            let text = String(decoding: data, as: UTF8.self)
            for secret in ["FIXTURE04566", "OTHER1234567", "Very private", "names go here", "PersonalName", "test@example.net", "16:18:23:00:11:12"] {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(secret), "\(path) leaked \(secret)")
            }
            if path.hasSuffix(".json") { XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data)) }
        }
        XCTAssertFalse(report.assessment.critical.isEmpty)
        XCTAssertEqual(report.assessment.decision, "Do not pay")
        let reopened = try Report.reopen(XCTUnwrap(files["report.json"]))
        XCTAssertTrue(reopened.resumed)
        XCTAssertEqual(reopened.assessment().decision, "Do not pay")
        XCTAssertTrue(Report(reopened).html.contains(Report.resumeWarning))
    }

    func testHTMLAndMarkdownDoNotExecuteInput() throws {
        var session = fixture()
        session.seller.city = "<script> bad"
        session.seller.notes += " <img src='x' onerror='evil'> [track](https://example.org/a)"
        session.manual["keys"] = ManualResponse(status: .failed, notes: "</p><script>attack()</script>")
        session.measurements.append(Finding("attack", .battery, "<details open>", "<img onerror=alert(1)>", detail: "<script>alert(1)</script>"))
        let report = Report(session, options: ExportOptions(includeNotes: true))
        let html = report.html
        XCTAssertFalse(html.contains("<script"))
        XCTAssertFalse(html.contains("<img"))
        XCTAssertTrue(html.contains("default-src 'none'"))
        XCTAssertTrue(html.contains("&lt;script&gt;"))
        XCTAssertTrue(html.contains("names go here"))
        XCTAssertFalse(html.contains("test@example.net"))
        XCTAssertFalse(html.contains("PersonalName"))
        XCTAssertFalse(html.contains("16:18:23:00:11:12"))
        XCTAssertFalse(html.contains("FIXTURE04566"))
        XCTAssertFalse(report.markdown.contains("<script>"))
        XCTAssertFalse(report.markdown.contains("](https://example.org"))
        XCTAssertTrue(Report(session, options: ExportOptions(includeIdentifiers: true)).html.contains("FIXTURE04566"))
        XCTAssertFalse(Report(session, options: ExportOptions(includeIdentifiers: true)).html.contains("names go here"))
    }

    func testResumeBoundariesAndPartialInspection() throws {
        XCTAssertThrowsError(try Report.reopen(Data("{}".utf8)))
        XCTAssertThrowsError(try Report.reopen(Data(count: Report.maximumBytes + 1)))
        var session = fixture()
        session.phase = .running
        session.codes = "ADP000"
        session.manual["click"] = ManualResponse(status: .inconclusive)
        let reopened = try Report.reopen(Report.encode(Report(session)))
        XCTAssertEqual(reopened.phase, .cancelled)
        XCTAssertEqual(reopened.manual["click"]?.status, .inconclusive)
        XCTAssertEqual(reopened.codes, "ADP000")
        XCTAssertTrue(reopened.measurements.allSatisfy { $0.confidence == .low })
        XCTAssertNil(reopened.assessment().score)
    }

    func testEveryArchivedEntryRoundTrips() throws {
        let report = Report(fixture())
        let contents = try report.zip()
        let expected = try report.files()
        let archive = try Archive(data: contents, accessMode: .read)
        XCTAssertEqual(Array(archive).count, expected.count)
        for (name, original) in expected {
            let entry = try XCTUnwrap(archive["maccheck-report/" + name])
            var data = Data()
            let checksum = try archive.extract(entry) { data.append($0) }
            XCTAssertEqual(entry.checksum, checksum)
            XCTAssertEqual(original, data)
        }
        if let path = ProcessInfo.processInfo.environment["MACCHECK_FIXTURE_EXPORT"] {
            try contents.write(to: URL(fileURLWithPath: path), options: .atomic)
        }
    }
}
