import Foundation
import ZIPFoundation

public enum ReportError: LocalizedError {
    case invalid, tooLarge, archive
    public var errorDescription: String? {
        switch self {
        case .invalid: return "Choose report.json from a MacCheck report you exported with this version."
        case .tooLarge: return "The report exceeds the size limit. Choose a smaller MacCheck report."
        case .archive: return "Could not create the ZIP. Try another destination with enough free space."
        }
    }
}

/// A shareable snapshot. A report is never a signed attestation of hardware or ownership.
public struct Report: Codable, Sendable {
    public let schema: Int
    public let appVersion: String
    public let benchmarkVersion: String
    public let referenceRevision: String
    public let exportedAt: Date
    public let started: Date?
    public let ended: Date?
    public let resumed: Bool
    public let includesIdentifiers: Bool
    public let includesNotes: Bool
    public let phase: Phase
    public let mode: Mode
    public let selectedChecks: [Check]
    public let finishedChecks: [Check]
    public let seller: SellerInfo
    public let findings: [Finding]
    public let manual: [String: ManualResponse]
    public let assessment: Assessment
    public let methodology: [String]

    public static let maximumBytes = 8 * 1024 * 1024
    public static let resumeWarning = "Reopened report. Prior results came from a file. They are unverified and may describe a different Mac. Check the device and the original report before relying on them."

    public init(_ session: Inspection, options: ExportOptions = ExportOptions(), exportedAt: Date = Date()) {
        schema = MacCheckVersion.reportSchema
        appVersion = MacCheckVersion.app
        benchmarkVersion = BenchmarkEngine.version
        referenceRevision = BenchDatabase.revision
        self.exportedAt = exportedAt
        started = session.started
        ended = session.ended
        resumed = session.resumed
        includesIdentifiers = options.includeIdentifiers
        includesNotes = options.includeNotes
        phase = session.phase
        mode = session.mode
        selectedChecks = session.selected
        finishedChecks = session.completed
        let hidden = session.measurements.filter(\.sensitive).map(\.value) + [session.seller.serial]
        var seller = session.seller.cleaned(includeIdentifiers: options.includeIdentifiers, includeNotes: options.includeNotes)
        if !options.includeIdentifiers {
            for secret in hidden where (5...128).contains(secret.count) {
                if seller.country.localizedCaseInsensitiveContains(secret) { seller.country = "" }
                if seller.city.localizedCaseInsensitiveContains(secret) { seller.city = "" }
            }
        }
        if options.includeNotes {
            seller.notes = Privacy.note(seller.notes, includeIdentifiers: options.includeIdentifiers, knownSecrets: hidden)
        }
        self.seller = seller
        findings = session.findings(options: options)
        var answers = [String: ManualResponse]()
        for item in ManualCatalog.items {
            let answer = session.manual[item.id] ?? ManualResponse()
            let notes = options.includeNotes ? Privacy.note(answer.notes, includeIdentifiers: options.includeIdentifiers, knownSecrets: hidden) : ""
            answers[item.id] = ManualResponse(status: answer.status, notes: notes)
        }
        manual = answers
        assessment = Assessment(phase: session.phase, findings: findings)
        methodology = [
            "Measurements are snapshots from macOS or bounded application workloads. Observed means a value was read, without a verdict. Each row gives its source and confidence. A manual result is a buyer’s statement.",
            "High confidence denotes a direct well-defined signal. Medium denotes a limited measurement or human observation. Low denotes a gap, uncertain mapping or estimate. None is a probability.",
            "Throughput depends on AC power, Low Power Mode, other processes and cooling. Pressure does not measure die temperature. A fanless Air can slow during sustained use. No reference comparison means no equivalent verified baseline was applied.",
            "App-level memory tests cover only allocated pages. Temporary file tests include filesystem overhead. Hidden repairs, locked components, erased logs and intermittent failures may escape detection.",
            Assessment.rubric, Assessment.limits
        ]
    }

    public var configuration: String {
        let ids = ["hardware.model", "hardware.identifier", "hardware.chip", "hardware.memory", "storage.capacity"]
        let parts = ids.compactMap { key in
            findings.first { $0.id == key && !$0.sensitive && [.info, .passed, .warning].contains($0.status) }?.value
        }
        return parts.isEmpty ? "Configuration unconfirmed" : parts.joined(separator: " · ")
    }
    public var privacyLabel: String {
        var text = includesIdentifiers ? "Private · identifiers included" : "Device identifiers redacted"
        text += includesNotes ? " · notes included" : " · free-form notes omitted"
        return text
    }

    public var timestamp: String {
        ISO8601DateFormatter().string(from: started ?? exportedAt)
    }

    public var pending: [String] {
        findings.filter { $0.id.hasPrefix("manual.") && ![.manual, .failed].contains($0.status) }.map(\.title)
    }

    public func note(for f: Finding) -> String {
        guard f.id.hasPrefix("manual.") else { return "" }
        return manual[String(f.id.dropFirst(7))]?.notes ?? ""
    }

    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let writer = JSONEncoder()
        writer.dateEncodingStrategy = .iso8601
        writer.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try writer.encode(value)
    }

    /// Only read a user-selected JSON file. Never extract a ZIP, follow report links or run diagnostics on import.
    public static func reopen(_ data: Data) throws -> Inspection {
        guard data.count <= maximumBytes else { throw ReportError.tooLarge }
        let reader = JSONDecoder()
        reader.dateDecodingStrategy = .iso8601
        let identifiers: Set<String> = ["hardware.serial", "battery.serial", "battery.adapterserial"]
        guard let report = try? reader.decode(Report.self, from: data),
              report.schema == MacCheckVersion.reportSchema, report.appVersion == MacCheckVersion.app,
              report.manual.count <= ManualCatalog.items.count,
              report.manual.values.allSatisfy({ $0.notes.utf8.count <= 8192 }),
              report.seller.accessories.count <= SellerInfo.accessoryOptions.count,
              report.seller.notes.utf8.count <= 8192, report.seller.serial.utf8.count <= 128,
              report.findings.count <= 768,
              report.finishedChecks.count <= Check.allCases.count, report.selectedChecks.count <= Check.allCases.count,
              Set(report.selectedChecks).count == report.selectedChecks.count,
              Set(report.finishedChecks).count == report.finishedChecks.count,
              Set(report.finishedChecks).isSubset(of: Set(report.selectedChecks)),
              Set(report.findings.map(\.id)).count == report.findings.count,
              report.findings.allSatisfy({ row in
                  row.id.range(of: #"^[A-Za-z0-9._-]{1,96}\z"#, options: .regularExpression) != nil &&
                  (!row.sensitive || identifiers.contains(row.id)) &&
                  (!identifiers.contains(row.id) || row.value.utf8.count <= 128) &&
                  row.value.utf8.count <= 2048 && row.title.utf8.count <= 512 && row.detail.utf8.count <= 4096 &&
                  row.source.utf8.count <= 512 && row.samples.count <= 16_384 &&
                  row.samples.allSatisfy { $0.isFinite && abs($0) < 1e18 }
              })
        else { throw ReportError.invalid }
        var session = Inspection()
        session.resumed = true
        session.mode = report.mode
        session.started = report.started
        session.ended = report.ended
        session.phase = report.phase == .running ? .cancelled : report.phase
        session.selected = report.selectedChecks
        session.completed = report.finishedChecks
        session.seller = report.seller.cleaned(includeIdentifiers: report.includesIdentifiers, includeNotes: report.includesNotes)
        for item in ManualCatalog.items {
            if let response = report.manual[item.id], [.passed, .failed, .skipped, .untested, .inconclusive].contains(response.status) {
                session.manual[item.id] = ManualResponse(status: response.status,
                    notes: report.includesNotes ? String(response.notes.prefix(1024)) : "")
            }
        }
        session.codes = report.findings.compactMap { row -> String? in
            guard row.id.hasPrefix("apple.") else { return nil }
            return row.id == "apple.invalid" ? "?" : String(row.id.dropFirst(6))
        }.joined(separator: " ")
        let serialEvidence = report.findings.filter {
            $0.id == "previous.serialComparison" || ($0.id == "claim.hardware.serial" && session.seller.serial.isEmpty)
        }
        // A second export must preserve an earlier mismatch, even when the user typed a
        // new serial after reopening and the original reading was already redacted.
        if let row = serialEvidence.first(where: { $0.critical || $0.status == .failed }) ?? serialEvidence.first {
            let mismatch = row.critical || row.status == .failed
            session.measurements.append(Finding("previous.serialComparison", .security, "Previous serial comparison",
                                                mismatch ? "Mismatch in prior report" : "Check the original record",
                                                status: mismatch ? .failed : .inconclusive, source: "Prior report",
                                                confidence: .low, critical: mismatch))
        }
        for row in report.findings where !row.id.hasPrefix("manual.") && !row.id.hasPrefix("apple.") {
            if row.id.hasPrefix("claim.") || row.id == "previous.serialComparison" { continue }
            let confidential = identifiers.contains(row.id)
            session.measurements.append(Finding(row.id, row.area, Privacy.importedText(row.title),
                                                Privacy.importedText(row.value), status: row.status,
                                                detail: Privacy.importedText(row.detail), source: Privacy.importedText(row.source), confidence: .low,
                                                sensitive: confidential, critical: row.critical, samples: row.samples))
        }
        return session
    }

    /// Every exported path is a program constant. No filenames are derived from user text or device data.
    public func files() throws -> [String: Data] {
        var result = [
            "report.json": try Self.encode(self),
            "report.md": Data(markdown.utf8), "report.html": Data(html.utf8),
            "summary.txt": Data(summary.utf8),
            "ai-analysis-prompt.md": Data(Self.aiPrompt.utf8),
            "seller-information.json": try Self.encode(seller),
            "physical-inspection.json": try Self.encode(manual)
        ]
        for area in Area.allCases {
            result["\(area.rawValue).json"] = try Self.encode(findings.filter { $0.area == area })
        }
        let measured = findings.filter { !$0.id.hasPrefix("manual.") && !$0.id.hasPrefix("claim.") && !$0.id.hasPrefix("apple.") }
        let benchmarks = measured.filter {
            [.cpu, .gpu, .memory, .storage, .thermal, .battery].contains($0.area) &&
            (!$0.samples.isEmpty || $0.id.hasSuffix(".comparison") || $0.source.contains("MacCheck") || $0.id.hasSuffix(".context"))
        }
        result["raw-diagnostics/observations.json"] = try Self.encode(measured)
        result["raw-diagnostics/README.txt"] = Data("Only allowlisted observations are retained. Raw command output, personal paths, audio, video, network identifiers and crash logs are excluded.".utf8)
        result["benchmark-results.json"] = try Self.encode(BenchmarkResults(version: benchmarkVersion,
            referenceRevision: referenceRevision, measurements: benchmarks))
        return result
    }

    public func zip() throws -> Data {
        let contents = try files()
        guard (contents["report.json"]?.count ?? 0) <= Self.maximumBytes else { throw ReportError.tooLarge }
        let archive = try Archive(accessMode: .create)
        for name in contents.keys.sorted() {
            guard let bytes = contents[name] else { continue }
            try archive.addEntry(with: "maccheck-report/" + name, type: .file, uncompressedSize: Int64(bytes.count),
                                 permissions: 0o600, compressionMethod: .deflate) { offset, length in
                let start = Int(offset)
                return bytes.subdata(in: start..<min(start + length, bytes.count))
            }
        }
        guard let data = archive.data, !data.isEmpty else { throw ReportError.archive }
        return data
    }
}

private struct BenchmarkResults: Encodable {
    let version: String
    let referenceRevision: String
    let measurements: [Finding]
}
