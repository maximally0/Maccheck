import Foundation
#if os(macOS)
import IOKit.ps
#endif

struct BatteryProbe {
    var registry: ProbeMap = [:]
    var source: ProbeMap = [:]
    var adapter: ProbeMap = [:]
    var powerProfile: ProbeMap = [:]

    private var pack: ProbeMap { ProbeValue.map(registry["BatteryData"]) }
    private var powerRecords: [ProbeMap] {
        let rows = ProbeValue.rows(powerProfile["SPPowerDataType"])
        return rows + rows.flatMap { ProbeValue.rows($0["_items"]) }
    }
    private func powerSection(_ key: String) -> ProbeMap {
        powerRecords.compactMap { $0[key] as? ProbeMap }.first ?? [:]
    }
    private var healthProfile: ProbeMap { powerSection("sppower_battery_health_info") }
    private var modelProfile: ProbeMap { powerSection("sppower_battery_model_info") }
    private var chargeProfile: ProbeMap { powerSection("sppower_battery_charge_info") }
    private var chargerProfile: ProbeMap {
        powerRecords.first { $0["_name"] as? String == "sppower_ac_charger_information" } ?? [:]
    }

    /// Signed battery current can be bridged as a two's-complement unsigned CFNumber.
    static func current(_ value: Any?) -> Double? {
        guard let n = ProbeValue.number(value),
              var signed = Int64(n.stringValue) ?? UInt64(n.stringValue).map({ Int64(bitPattern: $0) }) else { return nil }
        if signed > Int64(Int32.max) && signed <= Int64(UInt32.max) {
            signed = Int64(Int32(bitPattern: UInt32(signed)))
        }
        guard (-30_000...30_000).contains(signed) else { return nil }
        return Double(signed)
    }

    /// SMBus manufacture dates are packed as 7/4/5-bit year offset, month and day.
    /// Newer batteries sometimes expose a different format, so fail closed.
    static func manufactureDate(_ value: Any?, now: Date = Date()) -> String? {
        guard let word = ProbeValue.int(value, in: 1...65535) else { return nil }
        let y = 1980 + (word >> 9), m = (word >> 5) & 15, d = word & 31
        var calendar = Calendar(identifier: .gregorian)
        if let utc = TimeZone(secondsFromGMT: 0) { calendar.timeZone = utc }
        guard y >= 2005, (1...12).contains(m), (1...31).contains(d),
              let date = calendar.date(from: DateComponents(year: y, month: m, day: d)), date <= now,
              calendar.component(.day, from: date) == d else { return nil }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    private var full: Int? {
        // On Apple silicon MaxCapacity is typically a percentage. A 100 mAh
        // "battery" would silently turn a 100% charge into a spurious failure.
        let candidates = [registry["AppleRawMaxCapacity"], registry["NominalChargeCapacity"],
                          pack["NominalChargeCapacity"], pack["FullChargeCapacity"], registry["MaxCapacity"]]
        return candidates.compactMap { ProbeValue.int($0, in: 200...40_000) }.first
    }

    private var design: Int? {
        ProbeValue.int(registry["DesignCapacity"], in: 200...40_000)
            ?? ProbeValue.int(pack["DesignCapacity"], in: 200...40_000)
    }

    private var remaining: Int? {
        if let n = ProbeValue.int(registry["AppleRawCurrentCapacity"], in: 0...40_000)
            ?? ProbeValue.int(pack["RemainingCapacity"], in: 0...40_000) { return n }
        guard ProbeValue.int(registry["MaxCapacity"], in: 200...40_000) != nil else { return nil }
        return ProbeValue.int(registry["CurrentCapacity"], in: 0...40_000)
    }

    var sample: PowerSample? {
        guard ProbeValue.bool(registry["BatteryInstalled"]) != false, ProbeValue.bool(source["Is Present"]) != false,
              !registry.isEmpty || !source.isEmpty || !healthProfile.isEmpty || !chargeProfile.isEmpty else { return nil }
        var percent: Double?
        let pairs = [(source["Current Capacity"], source["Max Capacity"]),
                     (registry["CurrentCapacity"], registry["MaxCapacity"]),
                     (remaining as Any?, full as Any?)]
        for (raw, max) in pairs {
            guard let current = ProbeValue.int(raw, in: 0...40_000), let max = ProbeValue.int(max, in: 1...40_000),
                  current <= max else { continue }
            percent = 100 * Double(current) / Double(max)
            break
        }
        if percent == nil {
            percent = ProbeValue.int(chargeProfile["sppower_battery_state_of_charge"], in: 0...100).map(Double.init)
        }
        // Registry values are hundredths of a degree. IOPS defines its own
        // Temperature field in whole degrees. Never mix the two scales.
        let rawTemperature = ProbeValue.int(registry["Temperature"], in: 100...10_000)
            ?? ProbeValue.int(pack["Temperature"], in: 100...10_000)
        let temperature = rawTemperature.map { Double($0) / 100 }
            ?? ProbeValue.int(source["Temperature"], in: 1...100).map(Double.init)
        let voltage = ProbeValue.int(registry["Voltage"], in: 1_000...30_000)
            ?? ProbeValue.int(source["Voltage"], in: 1_000...30_000)
        let current = Self.current(registry["InstantAmperage"]) ?? Self.current(registry["Amperage"]) ?? Self.current(source["Current"])
        let connected: Bool?
        switch ProbeValue.text(source["Power Source State"]) {
        case "AC Power": connected = true
        case "Battery Power": connected = false
        default: connected = ProbeValue.bool(registry["ExternalConnected"])
            ?? ProbeValue.bool(chargerProfile["sppower_battery_charger_connected"])
        }
        let charging = ProbeValue.bool(source["Is Charging"]) ?? ProbeValue.bool(registry["IsCharging"])
            ?? ProbeValue.bool(chargeProfile["sppower_battery_is_charging"])
        return PowerSample(percent: percent, temperatureC: temperature,
                           onAC: connected, charging: charging, currentMA: current, voltageMV: voltage.map(Double.init))
    }

    private var reportedHealth: Int? {
        for key in ["sppower_battery_health_maximum_capacity", "sppower_battery_maximum_capacity", "sppower_battery_max_capacity"] {
            if let s = ProbeValue.text(healthProfile[key]), let n = ProbeValue.capture(s, #"^([0-9]{1,3})\s*%$"#),
               let health = Int(n), (0...100).contains(health) { return health }
            if let health = ProbeValue.int(healthProfile[key], in: 0...100) { return health }
        }
        return nil
    }

    private var condition: String? {
        // A nominal reading from one source must not hide a service warning from another.
        let fields = [source["BatteryHealthCondition"], healthProfile["sppower_battery_health"], source["BatteryHealth"]]
        let available = Set(fields.compactMap { ProbeValue.text($0)?.lowercased() })
        let states: [(String, [String])] = [
            ("Permanent failure", ["permanent battery failure"]),
            ("Replace now", ["replace now"]),
            ("Service recommended", ["service recommended", "service battery", "check battery", "sppower_battery_health_service"]),
            ("Poor", ["poor"]), ("Replace soon", ["replace soon"]), ("Fair", ["fair"]),
            ("Normal", ["normal", "good", "sppower_battery_health_good"])
        ]
        return states.first { !available.isDisjoint(with: $0.1) }?.0
    }

    func findings(model: String?) -> [Finding] {
        let iops = "IOKit · power sources"
        let smbus = "IOKit · AppleSmartBattery"
        let system = "System Information · Power"
        guard let sample else {
            return [Finding("battery.presence", .battery, "Internal battery", "Not detected",
                            status: model.flatMap(MacBookCatalog.model) == nil ? .unsupported : .inconclusive,
                            detail: "No internal battery readings were available. Check System Settings and inspect the battery before testing unplugged.",
                            source: iops, confidence: .low)]
        }
        var results: [Finding] = []
        if let state = condition {
            let failed = state == "Permanent failure"
            results.append(Finding("battery.condition", .battery, "Battery condition", state,
                                   status: failed ? .failed : state == "Normal" ? .passed : .warning,
                                   detail: failed ? "Stop stress testing and ask for service." :
                                    "Confirm in System Settings → Battery → Battery Health. A normal reading does not exclude swelling or intermittent faults.",
                                   source: "macOS power sources or System Information", confidence: .high, critical: failed))
        } else {
            results.append(Finding("battery.condition", .battery, "Battery condition", "Not reported", status: .inconclusive,
                                   detail: "Check Battery Health in System Settings.", source: iops))
        }
        if let n = ProbeValue.int(registry["CycleCount"], in: 0...100_000)
            ?? ProbeValue.int(healthProfile["sppower_battery_cycle_count"], in: 0...100_000) {
            let mapped = model.flatMap(MacBookCatalog.model) != nil
            results.append(Finding("battery.cycles", .battery, "Cycle count", "\(n)",
                                   status: mapped && n >= 1_000 ? .warning : .info,
                                   detail: mapped ? "Apple lists a 1,000-cycle limit for this model. Capacity and physical condition also matter." :
                                    "Check the model-specific limit in Apple Support article 102888.", source: "IOKit or System Information", confidence: .high))
        } else {
            results.append(Finding("battery.cycles", .battery, "Cycle count", "Unavailable", status: .unsupported, source: smbus))
        }
        if let design {
            results.append(Finding("battery.design", .battery, "Design capacity", "\(design) mAh", source: smbus))
        }
        if let full {
            results.append(Finding("battery.full", .battery, "Full-charge capacity", "\(full) mAh", source: smbus))
        }
        if let nominal = ProbeValue.int(registry["NominalChargeCapacity"] ?? pack["NominalChargeCapacity"], in: 200...40_000),
           nominal != full {
            results.append(Finding("battery.nominal", .battery, "Nominal charge capacity", "\(nominal) mAh",
                                   detail: "Controller estimate. It can differ from the current full-charge limit.", source: smbus))
        }
        if let remaining {
            results.append(Finding("battery.remaining", .battery, "Charge remaining", "\(remaining) mAh", source: smbus))
        }
        let health = reportedHealth
        var ratio: Double?
        var ratioSource = smbus
        if let full, let design {
            ratio = 100 * Double(full) / Double(design)
        } else if let nominal = ProbeValue.int(source["Nominal Capacity"], in: 1...1_000_000),
                  let original = ProbeValue.int(source["DesignCapacity"], in: 1...1_000_000) {
            // IOPS capacities may be normalized. Only the dimensionless ratio is comparable.
            ratio = 100 * Double(nominal) / Double(original)
            ratioSource = iops
        }
        if let health {
            results.append(Finding("battery.health", .battery, "Maximum capacity", "\(health)%",
                                   status: health < 80 ? .warning : .info,
                                   detail: "macOS health estimate compared with a new battery. Below 80% merits checking replacement costs.",
                                   source: system, confidence: .high))
        }
        if let ratio {
            let suspicious = ratio > 120 || ratio < 10
            let ratioKey = health == nil ? "battery.health" : "battery.ratio"
            let discrepancy = health.map { abs(Double($0) - ratio) >= 15 } ?? false
            results.append(Finding(ratioKey, .battery, "Full charge ÷ design", "\(ProbeValue.decimal(ratio))%",
                                   status: suspicious ? .inconclusive : (health == nil && ratio < 80) || discrepancy ? .warning : .info,
                                   detail: "Derived from raw capacities. Charging optimisation, calibration and temperature can shift the result." +
                                    (discrepancy || suspicious ? " Repeat the reading and compare Battery Health in System Settings." : ""),
                                   source: ratioSource, confidence: suspicious ? .low : .medium))
        } else if health == nil {
            results.append(Finding("battery.health", .battery, "Maximum capacity", "Unavailable", status: .inconclusive,
                                   detail: "Neither a system percentage nor comparable charge capacities were exposed.", source: system))
        }
        if let percent = sample.percent {
            results.append(Finding("battery.charge", .battery, "State of charge", "\(ProbeValue.decimal(percent))%", source: "IOKit or System Information"))
        }
        if let ac = sample.onAC {
            results.append(Finding("battery.power", .battery, "Power source", ac ? "AC" : "Battery", source: "IOKit or System Information", confidence: .high))
        }
        if let charging = sample.charging {
            results.append(Finding("battery.charging", .battery, "Charging", charging ? "Yes" : "No",
                                   detail: "A full battery, charging optimisation or a weak adapter can pause charging.", source: "IOKit or System Information"))
        }
        if let voltage = sample.voltageMV {
            results.append(Finding("battery.voltage", .battery, "Battery voltage", "\(Int(voltage)) mV", source: smbus))
        }
        if let current = sample.currentMA {
            results.append(Finding("battery.current", .battery, "Signed battery current", "\(Int(current)) mA",
                                   detail: "Positive indicates charge. Negative indicates discharge.", source: smbus))
            if let average = Self.current(registry["Amperage"]), average != current {
                results.append(Finding("battery.averagecurrent", .battery, "Controller average current", "\(Int(average)) mA",
                                       detail: "Smoothing and power transitions can make this differ from the instantaneous reading.",
                                       source: smbus))
            }
            if let voltage = sample.voltageMV {
                let watts = current * voltage / 1_000_000
                results.append(Finding("battery.flow", .battery, "Net battery power", "\(ProbeValue.decimal(watts, 2)) W",
                                       detail: "Signed snapshot estimated from current × voltage. This excludes power supplied directly to the computer.",
                                       source: smbus))
                if (sample.onAC == false && watts > 2) || (sample.charging == true && watts < -2) {
                    results.append(Finding("battery.consistency", .battery, "Power readings disagree", "Repeat after 1 minute",
                                           status: .warning, detail: "A recent power change or delayed sensor update can cause this. Check the charger and cable.",
                                           source: smbus, confidence: .low))
                }
            }
        }
        if let degrees = sample.temperatureC {
            let hot = degrees >= 45
            results.append(Finding("battery.temperature", .battery, "Battery temperature", "\(ProbeValue.decimal(degrees)) °C",
                                   status: hot ? .warning : .info,
                                   detail: hot ? "Above MacCheck's conservative testing limit. Stop workloads and let the device cool." : "",
                                   source: "IOKit · battery temperature", critical: hot))
        }
        if let cells = (registry["CellVoltage"] ?? pack["CellVoltage"]) as? [NSNumber],
           (2...8).contains(cells.count), let total = sample.voltageMV {
            let mv = cells.compactMap { ProbeValue.int($0, in: 1_000...5_000) }
            if mv.count == cells.count, let low = mv.min(), let high = mv.max(),
               abs(Double(mv.reduce(0, +)) - total) / total <= 0.1 {
                results.append(Finding("battery.cells", .battery, "Cell voltage spread", "\(high - low) mV",
                                       detail: "\(mv.count) readings from \(low) to \(high) mV. The spread can change with load and charge level.",
                                       source: smbus, confidence: .low, samples: mv.map(Double.init)))
            }
        }
        if let date = Self.manufactureDate(registry["ManufactureDate"] ?? pack["ManufactureDate"]) {
            results.append(Finding("battery.manufactured", .battery, "Reported manufacture date", date,
                                   detail: "Compare with the original purchase invoice. A later date can indicate a replacement. Ask for repair records.",
                                   source: "SMBus date field", confidence: .low))
        }
        if let maker = ProbeValue.token(registry["Manufacturer"] ?? pack["Manufacturer"] ?? modelProfile["sppower_battery_manufacturer"],
                                        "SMP|DSY|SWD|DYN|LGC|ATL|SUNWODA|Simplo|Sunwoda|Desay|Apple(?: Inc\\.)?") {
            results.append(Finding("battery.manufacturer", .battery, "Reported manufacturer", maker,
                                   detail: "A reported name cannot establish authenticity.", source: smbus))
        }
        let revisions = [("firmware_version", "firmware", "Pack firmware"),
                         ("hardware_revision", "revision", "Pack hardware revision"),
                         ("cell_revision", "cellrevision", "Cell revision")]
        for (key, id, title) in revisions {
            if let text = ProbeValue.token(modelProfile["sppower_battery_" + key], #"(?:0x)?[0-9a-fA-F]{1,8}"#) {
                results.append(Finding("battery.\(id)", .battery, title, text, source: system))
            }
        }
        let serials = [registry["Serial"], registry["BatterySerialNumber"], pack["Serial"],
                       source["Hardware Serial Number"], modelProfile["sppower_battery_serial_number"]]
        if let serial = serials.compactMap({ ProbeValue.token($0, "[A-Za-z0-9-]{6,40}") }).first {
            results.append(Finding("battery.serial", .battery, "Battery serial number", serial, source: "IOKit or System Information", sensitive: true))
        }
        let failures = source["BatteryFailureModes"] as? [Any] ?? []
        if !failures.isEmpty || ProbeValue.bool(source["Internal Failure"]) == true {
            // IOPSKeys.h defines these strings. Never expose arbitrary controller text.
            let labels = ["Safety Over-Voltage", "Charge Over-Temperature", "Discharge Over-Temperature",
                          "Cell Imbalance", "Charge FET", "Discharge FET", "Data Flush Fault", "Permanent AFE Comms",
                          "Periodic AFE Comms", "Charge Over-Current", "Discharge Over-Current", "Open Thermistor",
                          "Fuse Blown", "Externally Indicated Failure"]
            let reported = Set(failures.compactMap { ProbeValue.text($0)?.lowercased() })
            let known = labels.filter { reported.contains($0.lowercased()) }
            results.append(Finding("battery.failure", .battery, "Battery fault indicators",
                                   known.isEmpty ? "Battery failure indicated" : known.joined(separator: ", "),
                                   status: .failed, detail: "Stop testing and arrange an Apple service assessment.", source: iops, critical: true))
        }
        if sample.onAC != false {
            let details = ProbeValue.map(registry["AdapterDetails"]).merging(adapter) { _, latest in latest }
            if let power = ProbeValue.int(details["Watts"], in: 1...500)
                ?? ProbeValue.int(chargerProfile["sppower_ac_charger_watts"], in: 1...500) {
                results.append(Finding("battery.adapterwatts", .battery, "Adapter power", "\(power) W",
                                       detail: "Reported adapter rating or negotiated power, independent of current consumption. Check the cable and printed label.",
                                       source: "IOKit or System Information"))
            } else if sample.onAC == true {
                results.append(Finding("battery.adapterwatts", .battery, "Adapter power", "Not exposed", status: .unsupported, source: iops))
            }
            if let voltage = ProbeValue.int(details["AdapterVoltage"], in: 1000...60_000) {
                results.append(Finding("battery.adapter.voltage", .battery, "Reported adapter voltage", "\(voltage) mV",
                                       detail: "Selected adapter profile. Battery voltage is measured separately.", source: iops))
            }
            if let current = ProbeValue.int(details["Current"], in: 1...25_000) {
                results.append(Finding("battery.adapter.current", .battery, "Reported adapter current", "\(current) mA",
                                       detail: "Adapter rating or selected current limit. Actual draw varies with load.", source: iops))
            }
            if let model = ProbeValue.token(details["Model"] ?? details["ModelNumber"], "A[0-9]{4}")
                ?? ProbeValue.token(details["Name"], #"(?:Apple )?\d{1,3}\s?W (?:USB-C|MagSafe(?: [23])?) Power Adapter"#) {
                results.append(Finding("battery.adapter", .battery, "Power adapter model", model,
                                       detail: "Validate the model on the adapter itself. Electronic identification can be imitated.", source: iops))
            }
            let adapterID = ProbeValue.number(details["SerialNumber"])?.stringValue ?? ProbeValue.text(details["SerialNumber"])
            if let serial = ProbeValue.token(adapterID, "[A-Za-z0-9-]{5,40}") {
                results.append(Finding("battery.adapterserial", .battery, "Adapter serial number", serial, source: iops, sensitive: true))
            }
        }
        return results
    }
}

#if os(macOS)
extension BatteryProbe {
    static func capture(detailed: Bool = false) -> BatteryProbe {
        var probe = BatteryProbe()
        var keys = ["BatteryInstalled", "Temperature", "Voltage", "Amperage", "InstantAmperage",
                    "MaxCapacity", "CurrentCapacity", "ExternalConnected", "IsCharging"]
        if detailed {
            keys += ["BatteryData", "AdapterDetails", "CycleCount", "NominalChargeCapacity", "DesignCapacity",
                     "AppleRawMaxCapacity", "AppleRawCurrentCapacity", "ManufactureDate", "Manufacturer",
                     "CellVoltage", "BatterySerialNumber", "Serial"]
        }
        probe.registry = LocalProbe.registry("AppleSmartBattery", keys: keys)
        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
            for item in list {
                guard let data = IOPSGetPowerSourceDescription(snapshot, item)?.takeUnretainedValue() as? ProbeMap,
                      data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
                probe.source = data
                break
            }
        }
        if !detailed, probe.registry["Temperature"] == nil, !probe.registry.isEmpty {
            probe.registry["BatteryData"] = LocalProbe.registry("AppleSmartBattery", keys: ["BatteryData"])["BatteryData"]
        }
        if detailed, let adapter = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? ProbeMap {
            probe.adapter = adapter
        }
        return probe
    }
}

extension LocalProbe {
    func battery() -> [Finding] {
        context.progress(0.15, "Reading battery and charger")
        var snapshot = BatteryProbe.capture(detailed: true)
        if let t = snapshot.sample?.temperatureC { context.sample("Battery", t, "°C") }
        context.progress(0.52, "Checking system battery health")
        snapshot.powerProfile = profile(["SPPowerDataType"])
        let model = context.prior.first { $0.id == "hardware.identifier" }?.value ?? Self.sysText("hw.model")
        var results = snapshot.findings(model: model)
        results.append(Finding("battery.lowpower", .battery, "Low Power Mode",
                               ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off",
                               detail: "Power settings can affect benchmark results.", source: "ProcessInfo", confidence: .high))
        return results
    }
}
#endif
