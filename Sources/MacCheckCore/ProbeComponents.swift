import Foundation

/// System Information sometimes exposes a single unified memory record, sometimes
/// a bank list with DIMM status. Never return slot names, part serials or raw records.
struct ComponentProbe {
    let report: ProbeMap
    let physicalBytes: UInt64

    func memory() -> [Finding] {
        let chips = ProbeValue.rows(report["SPMemoryDataType"])
        let banks = chips.flatMap { ProbeValue.rows($0["_items"]) }
        let rows = banks.isEmpty ? chips : banks
        let source = "System Information · Memory"
        var result: [Finding] = []
        let known = rows.compactMap { row in
            ProbeValue.token(row["dimm_type"], #"(?i)(?:LP)?DDR[2-6](?:[XL])?"#)?.uppercased()
        }
        if !known.isEmpty {
            result.append(Finding("memory.type", .memory, "Memory technology", Set(known).sorted().joined(separator: ", "), source: source))
        }
        let vendors = rows.compactMap { row in
            ProbeValue.token(row["dimm_manufacturer"], "(?i)Samsung|Hynix|SK Hynix|Micron|Elpida|Kingston|Crucial|Apple")
        }
        if !vendors.isEmpty {
            result.append(Finding("memory.manufacturer", .memory, "Reported memory manufacturer",
                                  Set(vendors).sorted().joined(separator: ", "), source: source))
        }
        let rates = rows.compactMap { ProbeValue.token($0["dimm_speed"], #"\d{3,5} (?:MHz|MT/s)"#) }
        if !rates.isEmpty {
            result.append(Finding("memory.rated", .memory, "Reported memory speed", Set(rates).sorted().joined(separator: ", "), source: source))
        }
        let installed = rows.filter { row in
            let size = ProbeValue.text(row["dimm_size"])?.lowercased()
            let status = ProbeValue.text(row["dimm_status"])?.lowercased()
            return size != "empty" && status != "empty" && size != "dimm_empty"
        }
        let statuses = installed.compactMap { ProbeValue.text($0["dimm_status"])?.lowercased() }
        let errors = statuses.filter { ["failed", "failing", "error", "dimm_status_error", "dimm_status_failed"].contains($0) }
        if !errors.isEmpty {
            result.append(Finding("memory.module", .memory, "Memory hardware status",
                                  "\(errors.count) reported module errors", status: .failed,
                                  detail: "Do not apply further load. Check Apple Diagnostics and consult a technician.",
                                  source: source, critical: true))
        } else if !installed.isEmpty && statuses.count == installed.count && statuses.allSatisfy({ $0 == "ok" || $0 == "dimm_status_ok" }) {
            result.append(Finding("memory.module", .memory, "Memory hardware status", "OK for \(installed.count) reported modules",
                                  detail: "Module status cannot exclude intermittent memory errors.", source: source))
        } else {
            result.append(Finding("memory.module", .memory, "Memory hardware status", "No conclusive module status",
                                  status: .unsupported, detail: "Many models lack public error counters. Use pattern verification and Apple Diagnostics.",
                                  source: source))
        }
        let hardware = ProbeValue.rows(report["SPHardwareDataType"]).first
        if let text = ProbeValue.text(hardware?["physical_memory"]),
           let raw = ProbeValue.capture(text, #"^([0-9]{1,4})\s*GB$"#),
           let gb = UInt64(raw), gb > 0, physicalBytes > 0 {
            let matches = gb * 1_073_741_824 == physicalBytes
            result.append(Finding("hardware.memorymatch", .hardware, "Memory capacity cross-check",
                                  matches ? "Local readings agree" : "Local readings differ", status: matches ? .info : .warning,
                                  detail: "System Information lists \(gb) GB. Compare with About This Mac and the listing. Software readings can share a source.",
                                  source: "ProcessInfo + System Information"))
        }
        return result
    }

    func display() -> [Finding] {
        let displays = ProbeValue.rows(report["SPDisplaysDataType"]).flatMap { ProbeValue.rows($0["spdisplays_ndrvs"]) }
        let source = "System Information · Graphics"
        for display in displays {
            let connection = ProbeValue.text(display["spdisplays_connection_type"])?.lowercased() ?? ""
            let kind = ProbeValue.text(display["spdisplays_display_type"])?.lowercased() ?? ""
            guard connection == "spdisplays_internal" || connection == "spdisplays_builtin"
                    || kind.hasPrefix("spdisplays_built-in-") else { continue }
            var results: [Finding] = []
            if let pixels = ProbeValue.token(display["_spdisplays_pixels"], #"\d{3,5}\s?[x×]\s?\d{3,5}"#) {
                results.append(Finding("display.panel", .display, "Internal display pixels", pixels, source: source))
            }
            let types = [
                "spdisplays_built-in-liquid-retina-xdr": "Liquid Retina XDR",
                "spdisplays_built-in-liquid-retina": "Liquid Retina",
                "spdisplays_built-in-retina": "Retina",
                "spdisplays_built-in-proled-xdr": "PROLED XDR",
                "spdisplays_built-in-lcd": "Built-in LCD"
            ]
            if let panel = types[kind] {
                results.append(Finding("display.type", .display, "Panel family", panel,
                                       detail: "Software identification cannot authenticate a display replacement.", source: source))
            }
            let depth = ProbeValue.text(display["spdisplays_depth"]) ?? ""
            let cg = ["CGSThirtytwoBitColor": "32", "CGSThirtyBitColor": "30", "CGSSixteenBitColor": "16"]
            if let bits = cg[depth] ?? ProbeValue.capture(depth, #"^spdisplays_(16|24|30|32|64)BitColor$"#) {
                results.append(Finding("display.depth", .display, "Framebuffer depth", "\(bits) bits",
                                       detail: "The graphics framebuffer may differ from physical panel bit depth.", source: source))
            }
            return results
        }
        return []
    }
}
