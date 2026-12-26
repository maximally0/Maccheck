import Foundation
#if os(macOS)
import IOKit
import CoreWLAN
import SystemConfiguration
#endif

struct ThermalProbe {
    let pressure: String
    var powerManagement: String?
    var sensors: [ProbeMap] = []
    var cooling: String?

    private func limit(_ key: String) -> Int? {
        let lines = (powerManagement ?? "").split(whereSeparator: \.isNewline)
        return lines.compactMap {
            ProbeValue.capture(String($0), #"^\s*"# + key + #"\s*=\s*([0-9]{1,3})\s*$"#)
                .flatMap { ProbeValue.int($0, in: 0...100) }
        }.last
    }

    func findings() -> [Finding] {
        let stop = pressure == "Serious" || pressure == "Critical"
        var readings = [
            Finding("thermal.pressure", .thermal, "Thermal pressure", pressure,
                    status: stop ? .warning : pressure == "Nominal" ? .passed : pressure == "Fair" ? .info : .inconclusive,
                    detail: stop ? "Let the Mac cool before continuing. Thermal pressure alone does not establish hardware failure." :
                        "A snapshot of macOS thermal pressure. A fanless notebook may slow under sustained load by design.",
                    source: "ProcessInfo · thermalState", confidence: .high, critical: stop)
        ]
        for (key, id, label) in [("CPU_Speed_Limit", "speedlimit", "CPU speed limit"),
                                 ("CPU_Scheduler_Limit", "scheduler", "CPU scheduling limit")] {
            if let value = limit(key) {
                readings.append(Finding("thermal.\(id)", .thermal, label, "\(value)%",
                                        status: value < 100 ? .warning : .info,
                                        detail: "A limit below 100% can reflect power management or thermal conditions. Recheck on suitable AC power when cool.",
                                        source: "pmset -g therm"))
            }
        }
        var temperatures = [String: [Double]]()
        var fans = [Double]()
        for sensor in sensors {
            guard let kind = ProbeValue.text(sensor["type"]),
                  let raw = ProbeValue.int(sensor["current-value"], in: 0...Int(Int32.max)) else { continue }
            switch kind {
            case "temperature", "temp":
                let celsius = Double(raw) / (kind == "temperature" ? 65_536 : 10)
                guard (1...130).contains(celsius) else { continue }
                let location = ProbeValue.text(sensor["location"])?.uppercased() ?? ""
                let key = location.contains("GPU") ? "GPU" : location.contains("CPU") ? "CPU" : "Other"
                temperatures[key, default: []].append(celsius)
            case "fanspeed", "fan-rpm":
                let rpm = Double(raw) / (kind == "fanspeed" ? 65_536 : 1)
                if (0...20_000).contains(rpm) { fans.append(rpm) }
            default: break
            }
        }
        let source = "I/O Registry · IOHWSensor"
        for kind in ["CPU", "GPU", "Other"] {
            let id = "thermal.sensor.\(kind.lowercased())"
            if let list = temperatures[kind], let max = list.max() {
                let hot = max >= 105 && kind != "Other"
                readings.append(Finding(id, .thermal, "\(kind) temperature", "\(ProbeValue.decimal(max)) °C",
                                        status: hot ? .warning : .info,
                                        detail: hot ? "A channel reached the 105 °C inspection cutoff. Let the Mac cool and retest." :
                                            "Highest of \(list.count) exposed sensor readings. Sensor locations differ by model.",
                                        source: source, confidence: .low, critical: hot, samples: list))
            } else if kind != "Other" {
                readings.append(Finding(id, .thermal, "\(kind) temperature", "Not exposed", status: .unsupported,
                                        detail: "Many Macs expose system pressure without individual sensor temperatures. Inspect sustained performance.",
                                        source: source))
            }
        }
        if !fans.isEmpty {
            let rpm = fans.map { ProbeValue.decimal($0, 0) }.joined(separator: ", ")
            readings.append(Finding("thermal.fans", .thermal, "Reported fan speeds", "\(rpm) rpm",
                                    detail: "Fans can stop at idle.", source: source, confidence: .low, samples: fans))
        } else if cooling == "Fanless" {
            readings.append(Finding("thermal.fans", .thermal, "Fans", "Fanless model", source: "Model catalog"))
        } else {
            readings.append(Finding("thermal.fans", .thermal, "Fan speeds", "Not exposed", status: .unsupported,
                                    detail: "Missing fan telemetry does not imply a faulty fan.", source: source))
        }
        return readings
    }
}

struct ConnectivityProbe {
    var profile: ProbeMap = [:]
    var wifiOn: Bool?
    var wifiRoute: Bool?
    var wifiSignal: Int?
    var wifiNoise: Int?
    var wifiRate: Double?
    var wifiStation = false

    func findings() -> [Finding] {
        let source = "CoreWLAN"
        let signal = wifiSignal.flatMap { (-120 ... -1).contains($0) ? $0 : nil }
        let rate = wifiRate.flatMap { $0.isFinite && $0 > 0 && $0 < 100_000 ? $0 : nil }
        var result = [
            Finding("peripherals.wifi", .peripherals, "Wi-Fi radio", wifiOn.map { $0 ? "On" : "Off" } ?? "Unavailable",
                    status: wifiOn == nil ? .unsupported : .info,
                    detail: "No networks are scanned or joined. Internet access is not tested.", source: source)
        ]
        if wifiOn == true {
            result.append(Finding("peripherals.wifiassociation", .peripherals, "Wi-Fi network association",
                                  wifiStation ? "Joined as a client" : "Not confirmed",
                                  status: wifiStation ? .info : .inconclusive,
                                  detail: "A client connection to an access point does not establish internet access. No network name is collected.",
                                  source: "CoreWLAN · interface mode"))
        }
        if let wifiRoute, wifiOn == true {
            result.append(Finding("peripherals.wifiroute", .peripherals, "Wi-Fi is a primary route",
                                  wifiRoute ? "Yes" : "No",
                                  detail: "A VPN or Ethernet connection can take priority. No test traffic is sent.",
                                  source: "SystemConfiguration · network state"))
        }
        if wifiOn == true, let signal {
            result.append(Finding("peripherals.rssi", .peripherals, "Wi-Fi signal", "\(signal) dBm",
                                  detail: "Distance and interference affect this measurement.", source: source))
            if let noise = wifiNoise, (-150 ... -1).contains(noise) {
                result.append(Finding("peripherals.noise", .peripherals, "Wi-Fi noise", "\(noise) dBm", source: source))
            }
        }
        if wifiOn == true, let rate {
            result.append(Finding("peripherals.rate", .peripherals, "Wi-Fi transmit link rate", "\(ProbeValue.decimal(rate)) Mb/s",
                                  detail: "Current radio link rate. Actual file transfers and internet speeds can be much lower.", source: source))
        }
        let bt = ProbeValue.rows(profile["SPBluetoothDataType"]).first
        let controller = ProbeValue.map(bt?["controller_properties"])
        let bluetooth: Bool?
        switch ProbeValue.text(controller["controller_state"] ?? bt?["controller_state"])?.lowercased() {
        case "attrib_on", "on": bluetooth = true
        case "attrib_off", "off": bluetooth = false
        default: bluetooth = nil
        }
        result.append(Finding("peripherals.bluetooth", .peripherals, "Bluetooth controller",
                              bluetooth.map { $0 ? "On" : "Off" } ?? "Unavailable",
                              status: bluetooth == nil ? .unsupported : .info,
                              detail: "Pair a test accessory with the seller's permission. No pairing or discovery is started.",
                              source: "System Information · Bluetooth"))
        if let connections = bt?["device_connected"] as? [Any] {
            result.append(Finding("peripherals.connected", .peripherals, "Bluetooth connections", "\(connections.count)",
                                  detail: "Count only. Device names and addresses are omitted.", source: "System Information · Bluetooth"))
        }
        let usbKey = ProbeValue.rows(profile["SPUSBHostDataType"]).isEmpty ? "SPUSBDataType" : "SPUSBHostDataType"
        for (key, label, id) in [(usbKey, "USB buses", "usb"), ("SPThunderboltDataType", "Thunderbolt / USB4 buses", "thunderbolt"),
                                 ("SPCardReaderDataType", "Card reader entries", "sd")] {
            let count = ProbeValue.rows(profile[key]).count
            result.append(Finding("peripherals.\(id)", .peripherals, label, count > 0 ? "\(count)" : "None reported",
                                  status: count > 0 ? .info : .unsupported,
                                  detail: "System inventory only. Test each available port with known-good accessories.",
                                  source: "System Information"))
        }
        return result
    }
}

#if os(macOS)
extension LocalProbe {
    func legacySensors() -> [ProbeMap] {
        var entries: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHWSensor"), &entries) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(entries) }
        var results: [ProbeMap] = []
        while results.count < 128 && !context.isCancelled() {
            let object = IOIteratorNext(entries)
            guard object != 0 else { break }
            results.append(Self.registryProperties(object, ["type", "current-value", "location"]))
            IOObjectRelease(object)
        }
        return results
    }

    func thermal() -> [Finding] {
        context.progress(0.1, "Reading thermal pressure")
        let pressure: String
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: pressure = "Nominal"
        case .fair: pressure = "Fair"
        case .serious: pressure = "Serious"
        case .critical: pressure = "Critical"
        @unknown default: pressure = "Unknown"
        }
        context.progress(0.45, "Reading available temperature and fan sensors")
        var probe = ThermalProbe(pressure: pressure)
        probe.sensors = legacySensors()
        probe.cooling = context.prior.first { $0.id == "hardware.cooling" }?.value
            ?? Self.sysText("hw.model").flatMap(MacBookCatalog.cooling)
        probe.powerManagement = output("/usr/bin/pmset", ["-g", "therm"], seconds: 3)
        return probe.findings()
    }

    func connectivity() -> [Finding] {
        context.progress(0.12, "Checking Wi-Fi without transmitting data")
        var probe = ConnectivityProbe()
        if let wifi = CWWiFiClient.shared().interface() {
            probe.wifiOn = wifi.powerOn()
            if probe.wifiOn == true {
                probe.wifiStation = wifi.interfaceMode() == .station
                probe.wifiSignal = wifi.rssiValue()
                probe.wifiNoise = wifi.noiseMeasurement()
                probe.wifiRate = wifi.transmitRate()
                if let bsd = wifi.interfaceName,
                   let store = SCDynamicStoreCreate(nil, "MacCheck" as CFString, nil, nil) {
                    let families = ["IPv4", "IPv6"].compactMap { family -> String? in
                        let key = "State:/Network/Global/\(family)" as CFString
                        let props = SCDynamicStoreCopyValue(store, key) as? ProbeMap
                        return props?["PrimaryInterface"] as? String
                    }
                    if !families.isEmpty { probe.wifiRoute = families.contains(bsd) }
                }
            }
        }
        context.progress(0.5, "Checking Bluetooth and peripheral buses")
        let modern = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
        let usb = modern ? "SPUSBHostDataType" : "SPUSBDataType"
        let common = ["SPBluetoothDataType", "SPThunderboltDataType", "SPCardReaderDataType"]
        probe.profile = profile(common + [usb])
        if modern && ProbeValue.rows(probe.profile[usb]).isEmpty && !context.isCancelled() {
            let fallback = profile((probe.profile.isEmpty ? common : []) + ["SPUSBDataType"])
            probe.profile.merge(fallback) { current, _ in current }
        }
        return probe.findings()
    }
}
#endif
