import Foundation

public enum Phase: String, Codable, Sendable {
    case notStarted, running, completed, cancelled, stopped
    public var title: String {
        switch self {
        case .notStarted: return "Not started"
        case .running: return "In progress"
        case .completed: return "Scan complete"
        case .cancelled: return "Cancelled"
        case .stopped: return "Safety stop"
        }
    }
}

public struct Inspection: Sendable {
    public var mode: Mode = .quick
    public var resumed = false
    public var started: Date?
    public var ended: Date?
    public var phase: Phase = .notStarted
    public var selected: [Check] = []
    public var completed: [Check] = []
    public var measurements: [Finding] = []
    public var seller = SellerInfo()
    public var manual: [String: ManualResponse] = [:]
    public var codes = ""
    public init() {}

    public func result(_ id: String) -> String? {
        measurements.first { $0.id == id && $0.status != .unsupported && $0.status != .untested }?.value
    }

    public var physicalSafetyStop: Bool {
        ManualCatalog.unsafeToRun(responses: manual, codes: codes)
    }

    public var completedManual: Int {
        ManualCatalog.items.filter { item in
            guard let response = manual[item.id] else { return false }
            return response.status == .passed || response.status == .failed
        }.count
    }

    public func findings(options: ExportOptions = ExportOptions()) -> [Finding] {
        var hidden = measurements.filter(\.sensitive).map(\.value)
        hidden.append(seller.serial.trimmingCharacters(in: .whitespacesAndNewlines))
        hidden = hidden.filter { (6...128).contains($0.count) && $0 != "[redacted]" }
        var all = measurements + seller.discrepancies(measurements)
        all += ManualCatalog.interpret(codes)
        for item in ManualCatalog.items {
            let response = manual[item.id] ?? ManualResponse()
            let status: Status
            switch response.status {
            case .passed: status = .manual
            case .failed, .skipped, .inconclusive, .untested: status = response.status
            default: status = .inconclusive
            }
            all.append(Finding("manual.\(item.id)", item.area, item.title, status.title,
                               status: status, detail: item.instructions, source: "Buyer inspection",
                               confidence: status == .manual || status == .failed ? .medium : .low,
                               critical: item.critical && status == .failed))
        }
        return all.map { Privacy.finding($0, shareIDs: options.includeIdentifiers, secrets: hidden) }
    }

    public func assessment() -> Assessment {
        Assessment(phase: phase, findings: findings())
    }
}

public struct AreaAssessment: Codable, Identifiable, Equatable, Sendable {
    public let area: Area
    public let status: Status
    public let observations: Int
    public let issues: Int
    public let unverified: Int
    public var id: Area { area }
}

public struct Assessment: Codable, Equatable, Sendable {
    public let categories: [AreaAssessment]
    public let outstandingOwnership: [String]
    public let securityReview: [String]
    public let missingEvidence: [String]
    public let critical: [String]
    public let leverage: [String]
    public let score: Int?
    public let decision: String
    public let guidance: String
    public let scoreReason: String

    public static let limits = "A local scan cannot prove ownership, exclude later company enrollment, confirm every part is original or guarantee future reliability. Require a documented transfer and a return option."
    public static let rubric = "Condition is a screening aid. It needs a completed inspection with local management checks, buyer-verified ownership steps, core workloads and key physical checks. Critical findings and unresolved configuration conflicts suppress the score. Each of 11 condition areas counts equally. A clear area earns 1, a warning 0.5 and a failed area 0. The percentage is rounded. An unavailable benchmark comparison is never a pass."

    public init(phase: Phase, findings: [Finding]) {
        let grouped = Dictionary(grouping: findings, by: \.area)
        let recorded = Set(findings.filter {
            [.passed, .manual, .failed, .warning, .info].contains($0.status)
        }.map(\.id))
        let verified = Set(findings.filter { $0.status == .manual }.map(\.id))
        let required = ManualCatalog.items.filter(\.required)
        outstandingOwnership = required.filter { !verified.contains("manual.\($0.id)") }.map(\.title)
        let restrictions = findings.filter { f in
            f.critical ||
            (f.status == .failed && [.cpu, .gpu, .memory, .storage, .hardware].contains(f.area))
        }
        critical = restrictions.map { "\($0.title) — \($0.value)" }
        securityReview = findings.filter { f in
            f.area == .security && !f.critical && (f.status.needsReview ||
                (["security.mdm", "security.ade"].contains(f.id) && !recorded.contains(f.id)))
        }.map { "\($0.title) — \($0.value)" }
        leverage = findings.filter { f in
            f.status.needsReview && !f.critical && f.area != .security && !restrictions.contains(f)
        }.map { "\($0.title) — \($0.value)" }

        let openGates = !outstandingOwnership.isEmpty
        categories = Area.allCases.map { area in
            let results = grouped[area] ?? []
            let states = Set(results.map(\.status))
            let status: Status
            if states.contains(.failed) { status = .failed }
            else if states.contains(.warning) { status = .warning }
            else if area == .security && openGates { status = .inconclusive }
            else if [.display, .peripherals, .physical, .security].contains(area) && states.contains(.manual) { status = .manual }
            else if states.contains(.passed) { status = .passed }
            else if states.contains(.manual) { status = .manual }
            else if states.contains(.info) { status = .info }
            else if states.contains(.inconclusive) { status = .inconclusive }
            else if states.contains(.unsupported) { status = .unsupported }
            else if states == [.skipped] { status = .skipped }
            else { status = .untested }
            return AreaAssessment(area: area, status: status,
                                  observations: results.filter { recorded.contains($0.id) }.count,
                                  issues: results.filter { $0.status.needsReview }.count,
                                  unverified: results.filter { !recorded.contains($0.id) }.count)
        }

        // A reversible lock is still a hard stop until resolved and the Mac is rechecked.
        let evidenceGroups: [(String, Set<String>)] = [
            ("Model identifier, processor and memory", ["hardware.identifier", "hardware.chip", "hardware.memory"]),
            ("Internal disk capacity", ["storage.capacity"]),
            ("Battery health, cycles and condition", ["battery.health", "battery.cycles", "battery.condition"]),
            ("CPU output verification", ["cpu.validation"]),
            ("Metal output verification", ["gpu.validation"]),
            ("Memory pattern verification", ["memory.patterns"]),
            ("Sequential and random disk transfers with readback", ["storage.sequentialRead", "storage.sequentialWrite",
                "storage.randomRead", "storage.randomWrite", "storage.validation"]),
            ("Thermal pressure during CPU and graphics tests", ["thermal.cpu", "thermal.gpu"])
        ]
        let handsOn: Set<String> = [
            "swelling", "wet", "liquid", "hinge", "chassis", "sleep", "glass", "pixels",
            "uniformity", "flicker", "keys", "click", "drag", "left", "right", "mic", "camera", "wifi", "usb"
        ]
        let condition = categories.filter { $0.area != .hardware }
        let evaluated = condition.allSatisfy { [.passed, .manual, .warning, .failed].contains($0.status) }
        let manualResults = Set(findings.filter { $0.status == .manual || $0.status == .failed }.map(\.id))
        // Older Intel systems may expose no Activation Lock state. Always require the
        // online reset and activation observations in addition to running the probes.
        let managedChecks = recorded.contains("security.mdm") && recorded.contains("security.ade") &&
            findings.contains { $0.id == "security.activation" && ![.skipped, .untested].contains($0.status) }
        let conflictingIdentity = findings.contains { row in
            row.status.needsReview && (row.area == .hardware || row.id == "storage.factory"
                || row.id.hasPrefix("claim.hardware.") || row.id == "claim.storage.capacity")
        }
        let missingMeasurements = evidenceGroups.filter { !$0.1.isSubset(of: recorded) }.map { $0.0 }
        let missingManual = ManualCatalog.items.filter { handsOn.contains($0.id) && !manualResults.contains("manual.\($0.id)") }
        let coreRun = missingMeasurements.isEmpty && managedChecks && !conflictingIdentity
        let manualRun = missingManual.isEmpty
        var gaps = missingMeasurements
        if !managedChecks { gaps.append("Local MDM and ADE evidence and an Activation Lock check") }
        if conflictingIdentity { gaps.append("Resolve the configuration discrepancy with the seller") }
        gaps += missingManual.map { "\($0.group.title) · \($0.title)" }
        if let reliability = categories.first(where: { $0.area == .reliability }),
           ![.passed, .manual, .warning, .failed].contains(reliability.status) {
            gaps.append("Apple Diagnostics result for reliability")
        }
        missingEvidence = gaps
        let quarantine = !critical.isEmpty
        if quarantine {
            scoreReason = "Resolve the critical findings before considering a price."
        } else if openGates {
            scoreReason = "Finish the ownership and online setup checks first."
        } else if conflictingIdentity {
            scoreReason = "Resolve the configuration discrepancy against the invoice, listing and Apple specifications."
        } else if !managedChecks {
            scoreReason = "Confirm local MDM and ADE status. Include Management & locks and review any unknown results."
        } else if phase != .completed || !coreRun {
            scoreReason = "A completed scan with battery, CPU, GPU, memory, disk and thermal evidence is required."
        } else if !manualRun {
            scoreReason = "Finish the key body, screen, keyboard, trackpad, sound, camera, Wi-Fi and USB checks."
        } else if !evaluated {
            scoreReason = "Some condition areas lack a conclusive check. Record Apple Diagnostics and review missing tests."
        } else {
            scoreReason = "Based on the evidence available in all 11 condition areas. Review every warning and unverified check."
        }
        if !quarantine && !openGates && phase == .completed && coreRun && manualRun && evaluated {
            let points = condition.reduce(0.0) { sum, category in
                sum + (category.status == .failed ? 0 : category.status == .warning ? 0.5 : 1)
            }
            score = Int((100 * points / Double(condition.count)).rounded())
        } else {
            score = nil
        }

        if quarantine {
            decision = "Do not pay"
            guidance = "Resolve the critical findings below. Ask for independent verification and repeat the affected checks before proceeding."
        } else if openGates {
            decision = "Ownership checks pending"
            guidance = "Keep payment on hold. Watch the seller remove their account, reset the Mac and complete setup online without Activation Lock or Remote Management."
        } else if phase != .completed || score == nil {
            decision = "Insufficient evidence"
            guidance = "The recorded ownership steps are complete. Fill the inspection gaps, confirm service costs and compare local prices before making an offer."
        } else if !securityReview.isEmpty {
            decision = "Review security before purchase"
            guidance = "Ask the seller to explain the flagged settings and verify them independently. Keep payment on hold until the concerns are resolved."
        } else if !leverage.isEmpty {
            decision = "Review before negotiating"
            guidance = "Price the repairs and confirm the seller’s claims. Negotiate only if the remaining risks and documented transfer terms are acceptable."
        } else {
            decision = "Ready for a price check"
            guidance = "No critical flags in the recorded evidence. Check equivalent local sales and secure written transfer terms before buying."
        }
    }
}
