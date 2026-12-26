import Foundation

extension ManualCatalog {
    public static let appleCodeURL = "https://support.apple.com/en-us/102334"
    public static let appleStartURL = "https://support.apple.com/en-us/102550"

    /// These are buyer-entered startup test results. They are never read from the Mac.
    public static func interpret(_ codes: String) -> [Finding] {
        let parsed = normalized(codes)
        let source = "Buyer-entered Apple Diagnostics · \(appleCodeURL)"
        var results = parsed.values.map { code -> Finding in
            let title = "Apple Diagnostics · \(code)"
            guard let codeInfo = codeIndex[code] else {
                return Finding("apple.\(code)", .reliability, title, "Unrecognized code",
                               status: .inconclusive, detail: "Check the spelling and consult Apple’s current code list. MacCheck cannot interpret this result.",
                               source: source, confidence: .low)
            }
            return Finding("apple.\(code)", codeInfo.area, title, codeInfo.message, status: codeInfo.status,
                           detail: codeInfo.action, source: source, confidence: .medium, critical: codeInfo.critical)
        }
        if parsed.invalid {
            results.append(Finding("apple.invalid", .reliability, "Apple Diagnostics input", "Check the entered codes",
                                   status: .inconclusive, detail: "Use only three letters followed by three digits per code. Separate with spaces or commas. Invalid entries are omitted.",
                                   source: source, confidence: .low))
        }
        return results
    }

    public static func unsafeToRun(responses: [String: ManualResponse], codes: String) -> Bool {
        responses["swelling"]?.status == .failed || responses["wet"]?.status == .failed ||
        codes.range(of: #"\bPPT005\b"#, options: [.caseInsensitive, .regularExpression]) != nil
    }

    // Avoid echoing free-form input in findings. Keep a strict, limited ASCII grammar.
    private static func normalized(_ text: String) -> (values: [String], invalid: Bool) {
        let bounded = String(decoding: text.utf8.prefix(512), as: UTF8.self)
        var invalid = text.utf8.count > 512
        var values: [String] = []
        for token in bounded.split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == ";" }) {
            let bytes = token.utf8
            guard bytes.count == 6,
                  bytes.prefix(3).allSatisfy({ (65...90).contains($0) || (97...122).contains($0) }),
                  bytes.suffix(3).allSatisfy({ (48...57).contains($0) }) else {
                invalid = true
                continue
            }
            let code = token.uppercased()
            if !values.contains(code) { values.append(code) }
        }
        // Never conceal an unsafe battery warning embedded in malformed input.
        if unsafeToRun(responses: [:], codes: text), !values.contains("PPT005") {
            values.insert("PPT005", at: 0)
            invalid = true
        }
        return (values, invalid)
    }

    struct AppleCode {
        let area: Area
        let message: String
        let action: String
        let status: Status
        let critical: Bool
    }

    // Exact numbers only. Apple intentionally leaves gaps. Never infer a result from a prefix.
    // Source: Apple Diagnostics reference codes, article 102334, published 15 Dec 2025.
    static let codeIndex: [String: AppleCode] = {
        var index: [String: AppleCode] = [:]
        let service = "Record this code. Ask Apple or an authorized service provider to investigate and quote any repairs before you pay."
        let adapter = "Reconnect the correct, undamaged power adapter at both ends and repeat diagnostics. Seek service if this persists."
        func add(_ prefix: String, _ numbers: [Int], _ area: Area, _ message: String,
                 _ action: String? = nil, status: Status = .warning, critical: Bool = false) {
            for number in numbers {
                let id = prefix + String(format: "%03d", number)
                index[id] = AppleCode(area: area, message: message, action: action ?? service,
                                      status: status, critical: critical)
            }
        }

        add("ADP", [0], .reliability, "No issue reported in the selected Apple test",
            "This code was entered manually. Other tests, hidden faults and ownership checks remain separate.", status: .manual)
        add("ALS", [1], .display, "Possible ambient light sensor fault")
        add("BMT", [1, 3, 4, 5], .peripherals, "Possible Touch ID sensor fault")
        add("CEH", [1, 2], .physical, "Possible housing latch issue",
            "This applies to a case with a handle. Confirm the model and code with the owner and refer to Apple.")
        add("CNT", Array(1...7), .peripherals, "Possible Ethernet hardware fault")
        add("CNW", [1, 3, 4, 5, 6, 9], .peripherals, "Possible Wi-Fi hardware fault")
        add("CNW", [7, 8], .peripherals, "No Wi-Fi networks detected",
            "Repeat near a known-good network. Range or the Wi-Fi hardware could explain this.", status: .inconclusive)
        add("DFR", [1], .peripherals, "Possible Touch Bar fault")
        add("IMU", [1], .peripherals, "Possible motion sensor fault")
        add("LAS", Array(1...4), .peripherals, "Possible lid sensor fault")
        add("NDC", [1, 3, 4, 5, 6], .peripherals, "Possible camera fault")
        add("NDD", [1], .peripherals, "Possible USB hardware fault",
            "Disconnect unnecessary accessories and retry with only essential input devices and Ethernet if needed. Seek service if repeated.")
        add("NDK", [1, 3, 4], .peripherals, "Possible keyboard fault")
        add("NDL", [1, 2], .peripherals, "Possible Bluetooth hardware fault")
        add("NDR", [1, 3, 4, 5, 6, 8], .peripherals, "Possible trackpad fault")
        add("NDR", [7], .peripherals, "External input device connected",
            "Disconnect external input devices and run the test again.", status: .inconclusive)
        add("NDT", Array(1...6), .peripherals, "Possible Thunderbolt fault",
            "Disconnect Thunderbolt accessories and repeat the test. Seek service if the issue remains.")
        add("NNN", [1], .security, "Apple Diagnostics could not find a serial number", status: .failed, critical: true)
        add("PFM", Array(1...7), .reliability, "Possible system management controller fault", status: .failed, critical: true)
        add("PFR", [1], .reliability, "Possible firmware problem", status: .failed, critical: true)
        add("PPF", [1, 3, 4], .thermal, "Possible fan fault", status: .failed, critical: true)
        add("PPM", [1], .memory, "Possible memory module fault", status: .failed, critical: true)
        add("PPM", Array(2...16), .memory, "Possible onboard memory fault", status: .failed, critical: true)
        add("PPN", [1, 2], .reliability, "Possible power management fault", status: .failed, critical: true)
        add("PPP", Array(1...8), .battery, "Possible adapter problem", adapter)
        add("PPP", [17], .battery, "Both ports of a dual USB-C adapter are in use",
            "Use one port on the 35 W dual-port adapter for the test.", status: .inconclusive)
        add("PPP", [18], .battery, "Connected adapter does not support fast charging",
            "Confirm that the adapter and cable support fast charging on this model.", status: .inconclusive)
        add("PPP", [20], .battery, "No power adapter detected", adapter, status: .inconclusive)
        add("PPR", [1], .cpu, "Possible processor fault", status: .failed, critical: true)
        add("PPT", [1], .battery, "Battery was not detected", status: .failed, critical: true)
        add("PPT", [2, 3], .battery, "Battery capacity has declined",
            "Allow for replacement soon. Get a local service quote.")
        add("PPT", [4], .battery, "Battery needs service",
            "On Intel, Apple suggests repeating with Option-D at startup. Seek service if repeated or on Apple silicon.")
        add("PPT", [5], .battery, "Stop using this Mac and shut down now",
            "The battery may be installed incorrectly. Do not charge or test this Mac. It needs professional service.",
            status: .failed, critical: true)
        add("PPT", [6], .battery, "Battery needs service")
        add("PPT", [7], .battery, "Battery capacity is significantly reduced",
            "Budget for battery replacement and seek a local service quote.")
        add("PPT", [21], .battery, "Charge too low to finish",
            "If the Mac is safe to charge, reach at least 6% and repeat the test.", status: .inconclusive)
        add("VDC", [1, 3, 4, 5, 6, 7], .peripherals, "Possible SD card reader fault")
        add("VDH", Array(1...4), .storage, "Possible storage device fault", status: .failed, critical: true)
        add("VDH", [5], .security, "macOS Recovery could not start", status: .failed, critical: true)
        add("VFD", Array(1...7), .display, "Possible display or graphics processor fault", status: .failed, critical: true)
        add("VFD", [8, 9], .peripherals, "Possible HDMI controller fault")
        add("VFD", [10], .peripherals, "Check Apple I/O card configuration",
            "Expected if an optional I/O card was removed. Confirm the model and code with Apple.")
        add("VFD", [11], .peripherals, "Possible antenna connector board fault")
        add("VFF", [1, 2, 3], .peripherals, "Possible audio hardware fault")
        return index
    }()
}
