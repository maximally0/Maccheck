import Foundation

/// All fields are untrusted. A claim can agree with a measurement but cannot make it true.
public struct SellerInfo: Codable, Equatable, Sendable {
    public var model = ""
    public var identifier = ""
    public var orderNumber = ""
    public var chip = ""
    public var cpuCores = ""
    public var gpuCores = ""
    public var memoryGB = ""
    public var storageGB = ""
    public var batteryHealth = ""
    public var batteryCycles = ""
    public var serial = ""
    public var price = ""
    public var currency = "INR"
    public var country = "India"
    public var city = ""
    public var condition = "Unspecified"
    public var warranty = "Unspecified"
    public var repairs = "Unspecified"
    public var accessories: [String] = []
    public var notes = ""
    public init() {}

    public static let conditions = ["Unspecified", "Like new", "Excellent", "Good", "Fair", "Damaged", "For repair"]
    public static let warranties = ["Unspecified", "None", "Apple limited warranty", "AppleCare+", "Seller warranty", "Other"]
    public static let repairOptions = ["Unspecified", "No repairs claimed", "Apple or authorised service", "Independent repair", "Unknown service provider", "Multiple repairs"]
    public static let accessoryOptions = ["Apple adapter", "Other adapter", "Charging cable", "Original box", "Case", "Hub", "Other"]
    public static let modelOptions = ["MacBook Air", "MacBook Pro", "MacBook Neo", "MacBook"]

    public var asking: String {
        let s = cleaned()
        return s.price.isEmpty ? "No asking price" : "\(s.currency) \(s.price)"
    }

    public var summary: [(String, String)] {
        let fields = [
            ("Asking price", asking), ("City", city), ("Country", country),
            ("Claimed model", model), ("Model identifier", identifier), ("Order number", orderNumber), ("Chip", chip),
            ("CPU cores", cpuCores), ("GPU cores", gpuCores), ("Memory (GB)", memoryGB),
            ("Storage (GB)", storageGB), ("Maximum battery capacity (%)", batteryHealth),
            ("Battery cycles", batteryCycles), ("Condition", condition), ("Warranty", warranty),
            ("Repairs", repairs), ("Accessories", accessories.joined(separator: ", ")),
            ("Provided serial", serial), ("Buyer-entered notes", notes)
        ]
        return fields.filter { !$0.1.isEmpty }
    }

    private static func canonical(_ value: String, pattern: String) -> String {
        let s = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.utf8.count <= 160,
              let found = s.range(of: "^(?:\(pattern))$", options: .regularExpression),
              found == s.startIndex..<s.endIndex else { return "" }
        return s
    }

    /// Exclude all free-form notes and serials unless the buyer opts in. Whitelist other fields.
    public func cleaned(includeIdentifiers: Bool = false, includeNotes: Bool = false) -> Self {
        var s = Self()
        s.model = Self.canonical(model, pattern: #"(?i)MacBook(?: (?:Neo|Air|Pro))?(?: (?:1[1-8](?:[.][0-9])?(?:-inch|″|")?|20[0-9]{2})){0,2}"#)
        s.identifier = Self.canonical(identifier, pattern: #"(?i)Mac(?:Book(?:Air|Pro)?)?[0-9]{1,3},[0-9]{1,3}"#)
        // Require the regional suffix, so an Apple serial pasted by mistake is never accepted.
        s.orderNumber = Self.canonical(orderNumber.uppercased(), pattern: #"[A-Z0-9]{4,12}/[A-Z]"#)
        s.chip = Self.canonical(chip, pattern: #"(?i)(?:Apple )?(?:M[0-9]{1,2}(?: (?:Pro|Max|Ultra))?|A[0-9]{1,2}(?: Pro)?|(?:Intel )?(?:Core )?[im][3579](?:-[0-9]{3,5}[A-Z]{0,3})?)"#)
        s.cpuCores = Self.canonical(cpuCores, pattern: #"[1-9][0-9]{0,2}"#)
        s.gpuCores = Self.canonical(gpuCores, pattern: #"[1-9][0-9]{0,2}"#)
        s.memoryGB = Self.canonical(memoryGB, pattern: #"[1-9][0-9]{0,3}"#)
        s.storageGB = Self.canonical(storageGB, pattern: #"[1-9][0-9]{0,5}"#)
        s.batteryHealth = Self.canonical(batteryHealth, pattern: #"(?:100|[1-9]?[0-9])%?"#)
            .replacingOccurrences(of: "%", with: "")
        s.batteryCycles = Self.canonical(batteryCycles, pattern: #"0|[1-9][0-9]{0,4}"#)
        if includeIdentifiers {
            s.serial = Self.canonical(serial.uppercased(), pattern: #"[A-Z0-9]{8,16}"#)
        }
        let amount = Self.canonical(price, pattern: #"(?:[0-9]{1,12}|[0-9]{1,3}(?:,[0-9]{2,3})*,[0-9]{3})(?:\.[0-9]{1,3})?"#)
        s.price = amount.replacingOccurrences(of: ",", with: "")
        s.currency = Self.canonical(currency.uppercased(), pattern: "[A-Z]{3}")
        if s.currency.isEmpty { s.currency = "Unspecified" }
        func region(_ text: String) -> String {
            Self.canonical(text, pattern: #"[\p{L}\p{M} .’()',\-]{1,64}"#)
        }
        s.country = region(country)
        s.city = region(city)
        if Self.conditions.contains(condition) { s.condition = condition }
        if Self.warranties.contains(warranty) { s.warranty = warranty }
        if Self.repairOptions.contains(repairs) { s.repairs = repairs }
        s.accessories = Self.accessoryOptions.filter(accessories.contains)
        if includeNotes { s.notes = Privacy.note(notes, includeIdentifiers: includeIdentifiers, knownSecrets: [serial]) }
        return s
    }

    public var invalidFields: [String] {
        let s = cleaned(includeIdentifiers: true)
        return [
            ("Model", model, s.model), ("Model identifier", identifier, s.identifier), ("Chip", chip, s.chip),
            ("CPU cores", cpuCores, s.cpuCores), ("GPU cores", gpuCores, s.gpuCores),
            ("Memory", memoryGB, s.memoryGB), ("Storage", storageGB, s.storageGB),
            ("Order number", orderNumber, s.orderNumber), ("Battery health", batteryHealth, s.batteryHealth),
            ("Battery cycles", batteryCycles, s.batteryCycles),
            ("Serial", serial, s.serial), ("Price", price, s.price), ("Country", country, s.country),
            ("City", city, s.city), ("Currency", currency, s.currency == "Unspecified" ? "" : s.currency)
        ].compactMap { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.2.isEmpty ? $0.0 : nil }
    }

    public func discrepancies(_ results: [Finding]) -> [Finding] {
        let s = cleaned(includeIdentifiers: true)
        var findings: [Finding] = []
        func check(_ key: String, _ name: String, _ claim: String, _ area: Area = .hardware,
                   critical: Bool = false, explanation: String = "",
                   match: (String, String) -> Bool? = { $0.caseInsensitiveCompare($1) == .orderedSame }) {
            guard !claim.isEmpty else { return }
            let measurement = results.first {
                $0.id == key && $0.value != "[redacted]" && [.passed, .info, .warning, .failed].contains($0.status)
            }
            let agreement = measurement.flatMap { match(claim, $0.value) }
            let value: String
            let status: Status
            switch agreement {
            case true:
                status = .info
                value = "Consistent with claim"
            case false:
                status = critical ? .failed : .warning
                if !critical, let reading = measurement, !reading.sensitive {
                    let units = ["storage.capacity": " GB", "hardware.memory": " GB", "battery.health": "%"]
                    value = "Listed \(claim)\(units[key] ?? "") · observed \(reading.value)"
                } else {
                    value = "Does not match claim"
                }
            default:
                status = .inconclusive
                value = "Could not compare"
            }
            let detail = [explanation, "Compare the listing, invoice and the Mac in person."].filter { !$0.isEmpty }.joined(separator: " ")
            findings.append(Finding("claim.\(key)", area, "Advertised \(name)", value, status: status,
                                    detail: detail, source: "Buyer entry compared with \(key)",
                                    confidence: agreement == nil ? .low : .medium, critical: critical && agreement == false))
        }
        check("hardware.model", "model", s.model) { input, result in
            let normalize: (String) -> String = { $0.lowercased().replacingOccurrences(of: "-inch", with: "").replacingOccurrences(of: "″", with: "").replacingOccurrences(of: "\"", with: "") }
            let spec = normalize(input).split(separator: " ").map(String.init)
            let actual = normalize(result).split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "." }).map(String.init)
            guard actual.contains("macbook") else { return nil }
            let families = ["air", "pro", "neo"]
            guard spec.filter(families.contains) == actual.prefix(2).filter(families.contains) else { return false }
            for raw in spec where raw.first?.isNumber == true {
                // Apple uses a nominal 13, 14, 15 or 16-inch class for fractional panel diagonals.
                let n = String(raw.split(separator: ".").first ?? raw[...])
                if !actual.contains(n) {
                    let hasValue = actual.contains { $0.first?.isNumber == true && (($0.count == 4) == (n.count == 4)) }
                    return hasValue ? false : nil
                }
            }
            return true
        }
        check("hardware.identifier", "model identifier", s.identifier)
        check("hardware.number", "order number", s.orderNumber,
              explanation: "Compare the full sales part number including its regional suffix, which can vary by market.") { input, value in
            guard value.contains("/") else { return nil }
            return input.caseInsensitiveCompare(value) == .orderedSame
        }
        check("hardware.chip", "processor", s.chip) { input, result in
            func normalize(_ text: String) -> String {
                ["apple ", "intel(r) ", "intel ", "core(tm) ", "core "].reduce(text.lowercased()) {
                    $0.replacingOccurrences(of: $1, with: "")
                }.trimmingCharacters(in: .whitespaces)
            }
            let a = normalize(input)
            let b = normalize(result)
            if a.hasPrefix("i") || a.hasPrefix("m") && result.lowercased().contains("intel") {
                return b == a || b.hasPrefix(a + "-") || b.hasPrefix(a + " ")
            }
            return a == b
        }
        func compareCount(_ text: String, _ measured: String) -> Bool? {
            guard let count = Int(text), let actual = Int(measured.prefix(while: \.isNumber)) else { return nil }
            return count == actual
        }
        check("hardware.cpu", "CPU core count", s.cpuCores, .cpu, match: compareCount)
        check("hardware.gpu", "GPU core count", s.gpuCores, .gpu, match: compareCount)
        check("hardware.memory", "memory", s.memoryGB, .memory, match: compareCount)
        check("battery.health", "battery health", s.batteryHealth, .battery,
              explanation: "Allows 2 percentage points for changes since listing. A raw capacity ratio is not equivalent to macOS Maximum Capacity.") { input, value in
            guard let expected = Int(input), value.hasSuffix("%"),
                  let actual = Int(value.dropLast()), (0...100).contains(actual),
                  results.first(where: { $0.id == "battery.health" })?.title == "Maximum capacity"
            else { return nil }
            return abs(expected - actual) <= 2
        }
        check("battery.cycles", "cycle count", s.batteryCycles, .battery,
              explanation: "Allows 3 cycles for use since listing. Check the date of the listing and any battery service.") { input, value in
            guard let expected = Int(input), let actual = Int(value), (0...100_000).contains(actual) else { return nil }
            return abs(expected - actual) <= 3
        }
        check("storage.capacity", "internal storage", s.storageGB, .storage,
              explanation: "Compares the physical disk with the nominal capacity in GB, allowing 10% for provisioning and units.") { text, result in
            guard let expected = Double(text), expected > 0,
                  let observed = Double(result.prefix(while: { $0.isNumber || $0 == "." })), result.contains("GB")
            else { return nil }
            return abs(observed / expected - 1) <= 0.10
        }
        check("hardware.serial", "serial number", s.serial, .security, critical: true,
              explanation: "A matching serial alone cannot authenticate a Mac.")
        for (index, label) in invalidFields.enumerated() {
            findings.append(Finding("claim.invalid.\(index)", .hardware, label, "Check the entry",
                                    status: .inconclusive, detail: "Invalid format. Value omitted from the report.", source: "Buyer entry", confidence: .low))
        }
        return findings
    }
}
