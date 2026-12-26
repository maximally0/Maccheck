import Foundation

/// Deliberately no access to Apple Account preferences, tokens, profile payloads,
/// enrollment servers or identifiers. Only unambiguous local status words survive.
struct SecurityProbe {
    var enrollment: String?
    var profiles: String?
    var profile: ProbeMap = [:]
    var sip: String?
    var signedVolume: String?
    var gatekeeper: String?
    var fileVault: String?

    private func lines(_ output: String?) -> [String] {
        (output ?? "").split(whereSeparator: \.isNewline).compactMap { ProbeValue.text(String($0)) }
    }

    private func enrollmentStatus(_ field: String) -> Bool? {
        let values = lines(enrollment).compactMap { line in
            ProbeValue.capture(line, #"^(?:"# + field + #")\s*:\s*(.*)$"#)?.lowercased()
        }
        // A positive status outranks conflicting negative lines. macOS can add
        // an approval or enrollment qualifier. Never persist the qualifier.
        if values.contains(where: { $0 == "yes" || $0.hasPrefix("yes (") }) { return true }
        if values == ["no"] { return false }
        return nil
    }

    private var profileEvidence: Finding {
        let source = "profiles list · configuration"
        let records = lines(profiles)
        let identifiers = records.filter { $0.lowercased().contains("profileidentifier:") || $0.lowercased().contains("profileidentifier =") }
        let count = records.compactMap { line in
            ProbeValue.capture(line, #"^There (?:are|is)\s+(\d+)\s+(?:user |system |device )?configuration profiles?\s+installed(?:\s.*)?\.?$"#)
                .flatMap { Int($0) }
        }.max()
        let empty = records.contains { line in
            line.lowercased().hasPrefix("there are no configuration profiles installed")
                || line.lowercased().hasPrefix("there are no profiles installed")
        }
        let observed = max(count ?? 0, identifiers.count)
        if observed > 0 {
            return Finding("security.profiles", .security, "Configuration profiles", "\(observed) visible", status: .warning,
                           detail: "Have the seller show Device Management in System Settings. Check unfamiliar certificates, proxies, VPNs, restrictions and management payloads. A profile alone need not imply corporate control.",
                           source: source)
        }
        return Finding("security.profiles", .security, "Configuration profiles", empty || count == 0 ? "None visible in this scope" : "Not determined",
                       status: empty || count == 0 ? .info : .inconclusive,
                       detail: "A standard account may see only its own profiles. Review Device Management with the seller.",
                       source: source, confidence: .low)
    }

    private func restriction(_ key: String, _ label: String, _ flag: Bool?, _ source: String,
                             present: String, absent: String, next: String) -> Finding {
        Finding("security.\(key)", .security, label, flag.map { $0 ? present : absent } ?? "Unknown",
                status: flag.map { $0 ? Status.failed : .info } ?? .inconclusive,
                detail: next, source: source, confidence: flag == nil ? .low : .medium, critical: flag == true)
    }

    func findings() -> [Finding] {
        let hardware = ProbeValue.rows(profile["SPHardwareDataType"])
        let bridge = ProbeValue.rows(profile["SPiBridgeDataType"])
        let states = hardware.map { ProbeValue.text($0["activation_lock_status"])?.lowercased() ?? "" }
        let activation: Bool?
        if states.contains(where: { ["activation_lock_enabled", "enabled"].contains($0) }) {
            activation = true
        } else if states.count == 1 && ["activation_lock_disabled", "disabled"].contains(states[0]) {
            activation = false
        } else {
            activation = nil
        }
        let server = lines(enrollment).contains { ProbeValue.capture($0, #"^MDM server\s*:\s*(https?://\S+)$"#) != nil }
        let status = enrollmentStatus("MDM enrollment")
        let mdm = server && status != true ? nil : status
        let ade = enrollmentStatus("Enrolled via DEP|Enrolled via ADE|Enrolled via Automated Device Enrollment")
        let enrollmentSource = "profiles status · local enrollment"
        var result = [
            restriction("mdm", "Device management (MDM)", mdm, enrollmentSource, present: "Enrolled", absent: "No local enrollment reported",
                        next: "Do not pay while managed. Have the organization confirm release, then witness online setup through the desktop."),
            restriction("ade", "Automated enrollment (ADE / DEP)", ade, enrollmentSource, present: "Enrollment reported", absent: "No local enrollment reported",
                        next: "This checks past or current local enrollment only. A future or deferred organization assignment can still appear."),
            restriction("activation", "Activation Lock", activation, "System Information · Hardware", present: "Enabled", absent: "Reported disabled",
                        next: "The seller must remove Find My and their account. Require a seller-authorized reset and internet-connected activation without a previous owner's credentials."),
            profileEvidence,
            Finding("security.findmy", .security, "Find My Mac", "Seller confirmation needed", status: .untested,
                    detail: "Check System Settings → Apple Account → iCloud → Find My Mac with the seller. MacCheck never reads account preferences.",
                    source: "Guided ownership check", confidence: .low),
            Finding("security.recovery", .security, "Firmware password or Recovery Lock", "Demonstration needed", status: .untested,
                    detail: "Ask the seller to demonstrate startup options and Recovery. Stop if a restriction cannot be resolved by the owner.",
                    source: "Guided ownership check", confidence: .low),
            Finding("security.repairs", .security, "Parts & Service history", "Check About with the seller", status: .untested,
                    detail: "On Apple silicon with macOS 26 or later, open System Settings → General → About → Parts & Service if shown. Look for unfinished calibration or locked parts. Absence cannot establish original components.",
                    source: "Apple Support · 123123 and 123128", confidence: .low)
        ]

        if server && mdm != true {
            result.append(Finding("security.mdmserver", .security, "Management server reference", "Review required", status: .warning,
                                  detail: "A management server was reported without a clear enrollment status. Ask for proof of organizational release before proceeding.",
                                  source: enrollmentSource, critical: true))
        }
        let policies = bridge.compactMap { row -> String? in
            switch ProbeValue.text(row["ibridge_secure_boot"])?.lowercased() {
            case "full security", "full": return "Full Security"
            case "medium security", "medium": return "Medium Security"
            case "reduced security", "reduced": return "Reduced Security"
            case "permissive security", "permissive": return "Permissive Security"
            case "no security", "disabled": return "No Security"
            default: return nil
            }
        }
        let boot = policies.first { $0 != "Full Security" } ?? (bridge.count == 1 ? policies.first : nil)
        result.append(Finding("security.boot", .security, "Startup security policy", boot ?? "Not exposed or unrecognised",
                              status: boot.map { $0 == "Full Security" ? Status.info : .warning } ?? .inconclusive,
                              detail: "Ask the seller to explain non-default security. Check Startup Security Utility in Recovery on supported Macs without changing it.",
                              source: "System Information · iBridge"))
        let protections: [(String, String, String?, String, String)] = [
            ("sip", "System Integrity Protection", sip, #"^System Integrity Protection status:\s*(enabled|disabled|unknown)\.?$"#, "csrutil status"),
            ("ssv", "Authenticated root", signedVolume, #"^Authenticated Root status:\s*(enabled|disabled|unknown)\.?$"#, "csrutil authenticated-root status"),
            ("gatekeeper", "Gatekeeper assessments", gatekeeper, #"^assessments\s+(enabled|disabled)\.?$"#, "spctl --status")
        ]
        for (key, label, output, pattern, source) in protections {
            let states = lines(output).compactMap { ProbeValue.capture($0, pattern)?.lowercased() }
            let enabled = states.count == 1 && states.first == "enabled"
            let disabled = states.contains("disabled")
            let customized = lines(output).contains { $0.lowercased().contains("custom configuration") }
            result.append(Finding("security.\(key)", .security, label,
                                  customized ? "Custom configuration" : disabled ? "Disabled" : enabled ? "Enabled" : "Unknown",
                                  status: customized || disabled ? .warning : enabled ? .passed : .inconclusive,
                                  detail: "This describes local software protection only. Leave security settings unchanged during inspection.", source: source))
        }
        let encryption = lines(fileVault).compactMap { ProbeValue.capture($0, #"^FileVault is (On|Off)\.?$"#) }.first
        result.append(Finding("security.filevault", .security, "FileVault", encryption ?? "Unknown",
                              status: encryption == nil ? .inconclusive : .info,
                              detail: "Disk encryption is separate from ownership and Activation Lock.", source: "fdesetup status"))
        return result
    }
}

#if os(macOS)
extension LocalProbe {
    func security() -> [Finding] {
        var probe = SecurityProbe()
        context.progress(0.05, "Reading local device management status")
        probe.enrollment = output("/usr/bin/profiles", ["status", "-type", "enrollment"])
        context.progress(0.24, "Counting visible configuration profiles")
        probe.profiles = output("/usr/bin/profiles", ["list", "-type", "configuration"])
        context.progress(0.42, "Checking Activation Lock and startup security")
        probe.profile = profile(["SPHardwareDataType", "SPiBridgeDataType"])
        // Some macOS releases reject the entire request when iBridge is unavailable.
        if probe.profile["SPHardwareDataType"] == nil {
            probe.profile = profile(["SPHardwareDataType"])
        }
        context.progress(0.70, "Reading integrity protection settings")
        probe.sip = output("/usr/bin/csrutil", ["status"])
        probe.signedVolume = output("/usr/bin/csrutil", ["authenticated-root", "status"])
        probe.gatekeeper = output("/usr/sbin/spctl", ["--status"])
        probe.fileVault = output("/usr/bin/fdesetup", ["status"])
        return probe.findings()
    }
}
#endif
