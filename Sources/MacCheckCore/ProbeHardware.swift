import Foundation
#if os(macOS)
import CoreGraphics
import Metal
#endif

/// Hardware identifiers are grouped where Apple uses more than one chip bin for a chassis.
/// The processor is observed separately, never inferred from the model identifier.
enum MacBookCatalog {
    // See docs/probes.md for the corresponding Apple support tables.
    static func model(_ id: String) -> String? {
        switch id {
        case "Mac18,1": return "MacBook Pro (14-inch, M6, 2026)"
        case "Mac17,11", "Mac17,13": return "MacBook Pro (14-inch PROLED XDR, 2026)"
        case "Mac17,10", "Mac17,12": return "MacBook Pro (16-inch PROLED XDR, 2026)"
        case "Mac17,7", "Mac17,9": return "MacBook Pro (14-inch, 2026)"
        case "Mac17,6", "Mac17,8": return "MacBook Pro (16-inch, 2026)"
        case "Mac17,5": return "MacBook Neo (13-inch, 2026)"
        case "Mac17,4": return "MacBook Air (15-inch, M5, 2026)"
        case "Mac17,3": return "MacBook Air (13-inch, M5, 2026)"
        case "Mac17,2": return "MacBook Pro (14-inch, M5, 2025)"
        case "Mac16,13": return "MacBook Air (15-inch, M4, 2025)"
        case "Mac16,12": return "MacBook Air (13-inch, M4, 2025)"
        case "Mac16,5", "Mac16,7": return "MacBook Pro (16-inch, 2024)"
        case "Mac16,6", "Mac16,8": return "MacBook Pro (14-inch, 2024)"
        case "Mac16,1": return "MacBook Pro (14-inch, M4, 2024)"
        case "Mac15,13": return "MacBook Air (15-inch, M3, 2024)"
        case "Mac15,12": return "MacBook Air (13-inch, M3, 2024)"
        case "Mac15,7", "Mac15,9", "Mac15,11": return "MacBook Pro (16-inch, Nov 2023)"
        case "Mac15,6", "Mac15,8", "Mac15,10": return "MacBook Pro (14-inch, Nov 2023)"
        case "Mac15,3": return "MacBook Pro (14-inch, M3, Nov 2023)"
        case "Mac14,15": return "MacBook Air (15-inch, M2, 2023)"
        case "Mac14,6", "Mac14,10": return "MacBook Pro (16-inch, 2023)"
        case "Mac14,5", "Mac14,9": return "MacBook Pro (14-inch, 2023)"
        case "Mac14,7": return "MacBook Pro (13-inch, M2, 2022)"
        case "Mac14,2": return "MacBook Air (13-inch, M2, 2022)"
        case "MacBookAir10,1": return "MacBook Air (13-inch, M1, 2020)"
        case "MacBookPro18,1", "MacBookPro18,2": return "MacBook Pro (16-inch, 2021)"
        case "MacBookPro18,3", "MacBookPro18,4": return "MacBook Pro (14-inch, 2021)"
        case "MacBookPro17,1": return "MacBook Pro (13-inch, M1, 2020)"
        case "MacBookPro16,3": return "MacBook Pro (13-inch, 2020, two Thunderbolt 3 ports)"
        case "MacBookPro16,2": return "MacBook Pro (13-inch, 2020, four Thunderbolt 3 ports)"
        case "MacBookPro16,1", "MacBookPro16,4": return "MacBook Pro (16-inch, 2019)"
        case "MacBookPro15,4": return "MacBook Pro (13-inch, 2019, two Thunderbolt 3 ports)"
        case "MacBookPro15,3": return "MacBook Pro (15-inch, 2019)"
        case "MacBookPro15,2": return "MacBook Pro (13-inch, 2018 or 2019, four Thunderbolt 3 ports)"
        case "MacBookPro15,1": return "MacBook Pro (15-inch, 2018 or 2019)"
        case "MacBookPro14,3": return "MacBook Pro (15-inch, 2017)"
        case "MacBookPro14,2": return "MacBook Pro (13-inch, 2017, four Thunderbolt 3 ports)"
        case "MacBookPro14,1": return "MacBook Pro (13-inch, 2017, two Thunderbolt 3 ports)"
        case "MacBookPro13,3": return "MacBook Pro (15-inch, 2016)"
        case "MacBookPro13,2": return "MacBook Pro (13-inch, 2016, four Thunderbolt 3 ports)"
        case "MacBookPro13,1": return "MacBook Pro (13-inch, 2016, two Thunderbolt 3 ports)"
        case "MacBookPro12,1": return "MacBook Pro (13-inch, 2015)"
        case "MacBookPro11,4", "MacBookPro11,5": return "MacBook Pro (15-inch, 2015)"
        case "MacBookPro11,2", "MacBookPro11,3": return "MacBook Pro (15-inch, late 2013 or mid 2014)"
        case "MacBookPro11,1": return "MacBook Pro (13-inch, late 2013 or mid 2014)"
        case "MacBookAir9,1": return "MacBook Air (13-inch, 2020)"
        case "MacBookAir8,2": return "MacBook Air (13-inch, 2019)"
        case "MacBookAir8,1": return "MacBook Air (13-inch, 2018)"
        case "MacBookAir7,2": return "MacBook Air (13-inch, 2015 or 2017)"
        case "MacBookAir7,1": return "MacBook Air (11-inch, 2015)"
        case "MacBookAir6,2": return "MacBook Air (13-inch, 2013 or 2014)"
        case "MacBookAir6,1": return "MacBook Air (11-inch, 2013 or 2014)"
        case "MacBook10,1": return "MacBook (Retina, 12-inch, 2017)"
        case "MacBook9,1": return "MacBook (Retina, 12-inch, 2016)"
        case "MacBook8,1": return "MacBook (Retina, 12-inch, 2015)"
        default: return nil
        }
    }

    static func cooling(_ id: String) -> String? {
        guard let name = model(id) else { return nil }
        if name.hasPrefix("MacBook Air") {
            return id.hasPrefix("MacBookAir") && id != "MacBookAir10,1" ? "Active" : "Fanless"
        }
        return name.hasPrefix("MacBook Pro") ? "Active" : "Fanless"
    }

    /// A generation mismatch is an invitation to verify the listing, not proof of fraud.
    static func family(_ id: String) -> String? {
        guard model(id) != nil else { return nil }
        if id == "Mac17,5" { return "A18" }
        if id == "MacBookAir10,1" || id.hasPrefix("MacBookPro17,") || id.hasPrefix("MacBookPro18,") { return "M1" }
        if id.hasPrefix("MacBook") { return "Intel" }
        if id.hasPrefix("Mac14,") { return "M2" }
        if id.hasPrefix("Mac15,") { return "M3" }
        if id.hasPrefix("Mac16,") { return "M4" }
        if id.hasPrefix("Mac17,") { return "M5" }
        if id == "Mac18,1" { return "M6" }
        return nil
    }
}

struct HardwareProbe {
    var report: ProbeMap = [:]
    var machineID: String?
    var serial: String?
    var chipName: String?
    var gpuName: String?
    var gpuCores: Int?
    var coreCounts: [String: Int] = [:]

    func findings() -> [Finding] {
        let hw = ProbeValue.rows(report["SPHardwareDataType"]).first ?? [:]
        let spID = ProbeValue.token(hw["machine_model"], "[A-Za-z]{2,24}[0-9]{1,3},[0-9]{1,3}")
        let ownID = ProbeValue.token(machineID, "[A-Za-z]{2,24}[0-9]{1,3},[0-9]{1,3}")
        let modelID = ownID ?? spID ?? ""
        let category = ProbeValue.token(hw["machine_name"], "MacBook(?: Air| Pro| Neo)?")
        let catalog = MacBookCatalog.model(modelID)
        let source = "System Information · Hardware"
        var result: [Finding] = []
        result.append(Finding("hardware.model", .hardware, "Model", catalog ?? category ?? "Model not identified",
                              status: catalog == nil ? .inconclusive : .info,
                              detail: catalog == nil ? "Check About This Mac and Apple's model lookup." :
                                "Chassis generation by identifier. Confirm the processor separately. Some identifiers span more than one model year.",
                              source: catalog == nil ? source : "Apple model tables · MacCheck catalog"))
        result.append(Finding("hardware.identifier", .hardware, "Model identifier", modelID.isEmpty ? "Unavailable" : modelID,
                              status: modelID.isEmpty ? .inconclusive : .info, source: ownID == nil ? source : "sysctl · hw.model"))
        if let ownID, let spID, ownID != spID {
            result.append(Finding("hardware.modelmatch", .hardware, "Model identifiers disagree", "Recheck the computer",
                                  status: .warning, detail: "System Information and the kernel report different models.", source: source))
        }
        if let cooling = MacBookCatalog.cooling(modelID) {
            result.append(Finding("hardware.cooling", .hardware, "Cooling design", cooling,
                                  detail: cooling == "Fanless" ? "No fan is expected. Sustained performance can decline as the chassis warms." :
                                    "Fans can be stopped at idle. Check noise and airflow under load.", source: "Chassis design by model identifier"))
        }
        let sku = ProbeValue.token(hw["model_number"] ?? hw["part_number"], "[A-Z0-9]{4,14}(?:/[A-Z0-9])?")
        result.append(Finding("hardware.number", .hardware, "Model number", sku ?? "Not reported",
                              status: sku == nil ? .unsupported : .info,
                              detail: "Apple's order or part number may differ from the A-number on the case.", source: source))
        let spSerial = ProbeValue.token(hw["serial_number"], "[A-Za-z0-9]{8,16}")
        let registrySerial = ProbeValue.token(serial, "[A-Za-z0-9]{8,16}")
        if let value = registrySerial ?? spSerial {
            result.append(Finding("hardware.serial", .hardware, "Serial number", value, source: registrySerial == nil ? source : "IOPlatformExpertDevice",
                                  confidence: .high, sensitive: true))
        }
        let canCrossCheck = registrySerial != nil && spSerial != nil
        let matches = registrySerial == spSerial
        result.append(Finding("hardware.serialmatch", .hardware, "Serial cross-check",
                              !canCrossCheck ? "Incomplete" : matches ? "Local readings agree" : "Local readings disagree",
                              status: !canCrossCheck ? .inconclusive : matches ? .passed : .failed,
                              detail: "Both readings may come from the same board. Compare the serial on the case, invoice and Apple coverage page. A board replacement can change it.",
                              source: "I/O Registry + System Information", confidence: .medium, critical: canCrossCheck && !matches))

        let brandPattern = #"Apple [MA]\d{1,3}(?: Pro| Max| Ultra| Extreme| Fusion)?|Intel(?:\(R\))? [a-zA-Z0-9()@.+ \-]{2,100}"#
        let chip = ProbeValue.token(chipName, brandPattern) ?? ProbeValue.token(hw["chip_type"], brandPattern)
        if let chip {
            result.append(Finding("hardware.chip", .hardware, "Processor", chip, source: "CPU brand or System Information", confidence: .high))
            if let expected = MacBookCatalog.family(modelID) {
                let actual = chip.hasPrefix("Intel") ? "Intel" : ProbeValue.capture(chip, #"^Apple ([MA]\d+)\b"#)
                if let actual, actual != expected {
                    result.append(Finding("hardware.chipmatch", .hardware, "Chip and model disagree", "Expected \(expected) family",
                                          status: .warning, detail: "Verify About This Mac and Apple's model table before paying.",
                                          source: "CPU brand + model table"))
                }
            }
        } else {
            result.append(Finding("hardware.chip", .hardware, "Processor", "Not identified", status: .inconclusive, source: source))
        }
        let counts = [("cpu", "Physical CPU cores"), ("logical", "Logical CPU threads"),
                      ("performance", "Performance cores"), ("efficiency", "Efficiency cores"), ("super", "Super cores")]
        for (key, title) in counts {
            if let count = coreCounts[key], (1...4096).contains(count) {
                result.append(Finding("hardware.\(key)", .hardware, title, String(count), source: "sysctl · hw", confidence: .high))
            }
        }
        if chip?.hasPrefix("Apple") == true, coreCounts["performance"] == nil && coreCounts["efficiency"] == nil {
            result.append(Finding("hardware.cluster", .hardware, "CPU core types", "Labels unavailable", status: .unsupported,
                                  detail: "The processor did not expose named CPU performance levels.", source: "sysctl · hw.perflevel"))
        }
        let displays = ProbeValue.rows(report["SPDisplaysDataType"])
        if let gpu = ProbeValue.token(gpuName, #"(?:Apple [MA]\d{1,3}(?: Pro| Max| Ultra| Extreme| Fusion)?|(?:Intel|AMD|NVIDIA|ATI) [a-zA-Z0-9 ()@.+\-]{2,100})"#) {
            result.append(Finding("hardware.graphics", .hardware, "Default GPU", gpu, source: "Metal · default device"))
        }
        let profileCores = displays.first { (ProbeValue.text($0["sppci_model"]) ?? "").hasPrefix("Apple ") }
            .flatMap { ProbeValue.int($0["sppci_cores"], in: 1...512) }
        let cores = profileCores ?? gpuCores
        result.append(Finding("hardware.gpu", .hardware, "GPU cores", cores.map(String.init) ?? "Not exposed",
                              status: cores == nil ? .unsupported : .info,
                              source: profileCores == nil ? "I/O Registry · AGXAccelerator" : "System Information · Graphics"))
        let fields = [("boot_rom_version", "firmware", "System firmware"), ("os_loader_version", "loader", "OS loader"),
                      ("SMC_version_system", "smc", "SMC firmware")]
        for (key, id, title) in fields {
            if let version = ProbeValue.token(hw[key], #"[a-zA-Z0-9]+(?:[.\-][a-zA-Z0-9]+){1,10}(?: \([A-Za-z0-9. \-]+\))?"#) {
                result.append(Finding("hardware.\(id)", .hardware, title, version, source: source))
            }
        }
        for display in displays.flatMap({ ProbeValue.rows($0["spdisplays_ndrvs"]) }) {
            let connection = ProbeValue.text(display["spdisplays_connection_type"])?.lowercased() ?? ""
            guard connection == "spdisplays_internal" || connection == "spdisplays_builtin" else { continue }
            if let pixels = ProbeValue.token(display["_spdisplays_pixels"], #"\d{3,5} [x×] \d{3,5}"#) {
                result.append(Finding("display.panel", .display, "Internal display pixels", pixels, source: "System Information · Graphics"))
            }
            break
        }
        return result
    }
}

#if os(macOS)
extension LocalProbe {
    func hardware() -> [Finding] {
        context.progress(0.08, "Reading model and processor")
        let expert = Self.registry("IOPlatformExpertDevice", keys: ["IOPlatformSerialNumber"])
        let graphics = Self.registry("AGXAccelerator", keys: ["gpu-core-count"])
        var stats = HardwareProbe()
        stats.machineID = Self.sysText("hw.model")
        stats.serial = expert["IOPlatformSerialNumber"] as? String
        stats.chipName = Self.sysText("machdep.cpu.brand_string")
        stats.gpuName = MTLCreateSystemDefaultDevice()?.name
        stats.gpuCores = ProbeValue.int(graphics["gpu-core-count"], in: 1...512)
        stats.coreCounts["cpu"] = Self.sysCount("hw.physicalcpu")
        stats.coreCounts["logical"] = Self.sysCount("hw.logicalcpu")
        for level in 0..<min(8, Self.sysCount("hw.nperflevels") ?? 2) {
            let base = "hw.perflevel\(level)"
            guard let label = Self.sysText("\(base).name")?.lowercased(),
                  ["performance", "efficiency", "super"].contains(label),
                  let count = Self.sysCount("\(base).physicalcpu") else { continue }
            stats.coreCounts[label, default: 0] += count
        }
        context.progress(0.28, "Reading system firmware and graphics")
        stats.report = profile(["SPHardwareDataType", "SPDisplaysDataType"])
        var result = stats.findings()
        context.progress(0.8, "Checking system version and display mode")
        let info = ProcessInfo.processInfo
        let version = info.operatingSystemVersion
        let os = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        let nativeARM = Self.sysCount("hw.optional.arm64") == 1 || Self.sysCount("sysctl.proc_translated") == 1
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = nativeARM ? "arm64" : "x86_64"
        #endif
        result.append(Finding("hardware.architecture", .hardware, "CPU architecture", architecture,
                              detail: Self.sysCount("sysctl.proc_translated") == 1 ? "Running under Rosetta. Results may differ from native execution." : "",
                              source: "Process architecture + sysctl", confidence: .high))
        let ram = Double(info.physicalMemory) / 1_073_741_824
        result.append(Finding("hardware.memory", .hardware, nativeARM || architecture == "arm64" ? "Unified memory" : "Installed memory",
                              "\(ProbeValue.decimal(ram, ram.rounded() == ram ? 0 : 2)) GB", source: "ProcessInfo · physicalMemory", confidence: .high))
        result.append(Finding("hardware.os", .hardware, "macOS", os, source: "ProcessInfo", confidence: .high))
        if let build = ProbeValue.token(Self.sysText("kern.osversion"), #"\d{1,3}[A-Za-z]\d{1,8}[a-zA-Z]?"#) {
            result.append(Finding("hardware.build", .hardware, "System build", build, source: "sysctl · kern.osversion", confidence: .high))
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        if CGGetOnlineDisplayList(16, &ids, &count) == .success {
            let online = ids.prefix(Int(count))
            let external = online.filter { CGDisplayIsBuiltin($0) == 0 }.count
            result.append(Finding("display.external", .display, "Other online displays", "\(external)",
                                  detail: "Can include virtual displays. Check every physical connector separately.", source: "Core Graphics"))
            if let id = online.first(where: { CGDisplayIsBuiltin($0) != 0 }), let mode = CGDisplayCopyDisplayMode(id) {
                result.append(Finding("display.mode", .display, "Built-in display mode",
                                      "\(mode.pixelWidth) × \(mode.pixelHeight) px",
                                      detail: "Looks like \(mode.width) × \(mode.height). A scaled mode may differ from native panel resolution.", source: "Core Graphics"))
                if mode.refreshRate.isFinite && mode.refreshRate > 0 {
                    result.append(Finding("display.refresh", .display, "Active refresh rate", "\(ProbeValue.decimal(mode.refreshRate)) Hz",
                                          detail: "Variable refresh and maximum panel rates may differ.", source: "Core Graphics"))
                }
                let size = CGDisplayScreenSize(id)
                if size.width > 0 && size.height > 0 {
                    let diagonal = hypot(size.width, size.height) / 25.4
                    result.append(Finding("display.diagonal", .display, "Reported diagonal", "\(ProbeValue.decimal(Double(diagonal))) inches",
                                          detail: "Approximate physical dimensions from display metadata.", source: "Core Graphics"))
                }
            } else {
                result.append(Finding("display.mode", .display, "Built-in display", "No active mode reported", status: .inconclusive, source: "Core Graphics"))
            }
        }
        return result
    }
}
#endif
