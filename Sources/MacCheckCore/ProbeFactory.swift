import Foundation

/// Offline facts from the model-specific Apple Tech Specs pages, reviewed
/// 2026-12-26. The article number is kept with each row for independent review.
/// No benchmark results, age estimates, measurements or performance targets.
struct FactorySpec {
    struct Option {
        let chip: String
        let cpu: Int
        let gpu: Int
        let memory: [Int]

        init(_ chip: String, _ cpu: Int, _ gpu: Int, _ memory: [Int]) {
            self.chip = "Apple " + chip
            self.cpu = cpu
            self.gpu = gpu
            self.memory = memory
        }
    }

    let article: Int
    let panel: String
    let storageGB: [Int]
    let options: [Option]
    var source: String { "https://support.apple.com/en-us/\(article)" }

    private init(_ article: Int, _ panel: String, _ storageGB: [Int], _ options: [Option]) {
        self.article = article
        self.panel = panel
        self.storageGB = storageGB
        self.options = options
    }

    /// A row covers the full group of identifiers listed on a single spec sheet.
    /// Use an envelope of storage options across all chip tiers for that chassis.
    static func lookup(_ model: String) -> FactorySpec? {
        let retina = "13.3-inch · 2560 × 1600"
        let air13 = "13.6-inch · 2560 × 1664"
        let air15 = "15.3-inch · 2880 × 1864"
        let pro14 = "14.2-inch · 3024 × 1964"
        let pro16 = "16.2-inch · 3456 × 2234"
        let small = [256, 512, 1000, 2000]
        let standard = [512, 1000, 2000]
        let large = [512, 1000, 2000, 4000, 8000]
        let m1High = [Option("M1 Pro", 10, 16, [16, 32]), Option("M1 Max", 10, 24, [32, 64]),
                      Option("M1 Max", 10, 32, [32, 64])]
        let m2High = [Option("M2 Pro", 12, 19, [16, 32]), Option("M2 Max", 12, 30, [32, 64]),
                      Option("M2 Max", 12, 38, [32, 64, 96])]
        let m3High = [Option("M3 Pro", 12, 18, [18, 36]), Option("M3 Max", 14, 30, [36, 96]),
                      Option("M3 Max", 16, 40, [48, 64, 128])]
        let m4High = [Option("M4 Pro", 14, 20, [24, 48]), Option("M4 Max", 14, 32, [36]),
                      Option("M4 Max", 16, 40, [48, 64, 128])]
        let m5High = [Option("M5 Pro", 18, 20, [24, 48, 64]), Option("M5 Max", 18, 32, [36]),
                      Option("M5 Max", 18, 40, [48, 64, 128])]
        let m5High14 = [Option("M5 Pro", 15, 16, [24, 48])] + m5High
        switch model {
        case "MacBookAir10,1":
            return Self(111883, retina, [128] + small, [.init("M1", 8, 7, [8, 16]), .init("M1", 8, 8, [8, 16])])
        case "MacBookPro17,1":
            return Self(111893, retina, small, [.init("M1", 8, 8, [8, 16])])
        case "MacBookPro18,3", "MacBookPro18,4":
            return Self(111902, pro14, large, [Option("M1 Pro", 8, 14, [16, 32]), Option("M1 Pro", 10, 14, [16, 32])] + m1High)
        case "MacBookPro18,1", "MacBookPro18,2":
            return Self(111901, pro16, large, m1High)
        case "Mac14,2":
            return Self(111867, air13, small, [.init("M2", 8, 8, [8, 16, 24]), .init("M2", 8, 10, [8, 16, 24])])
        case "Mac14,15":
            return Self(111346, air15, small, [.init("M2", 8, 10, [8, 16, 24])])
        case "Mac14,7":
            return Self(111869, retina, small, [.init("M2", 8, 10, [8, 16, 24])])
        case "Mac14,5", "Mac14,9":
            return Self(111340, pro14, large, [Option("M2 Pro", 10, 16, [16, 32])] + m2High)
        case "Mac14,6", "Mac14,10":
            return Self(111838, pro16, large, m2High)
        case "Mac15,12":
            return Self(118551, air13, small, [.init("M3", 8, 8, [8, 16, 24]), .init("M3", 8, 10, [8, 16, 24])])
        case "Mac15,13":
            return Self(118552, air15, small, [.init("M3", 8, 10, [8, 16, 24])])
        case "Mac15,3":
            return Self(117735, pro14, standard, [.init("M3", 8, 10, [8, 16, 24])])
        case "Mac15,6", "Mac15,8", "Mac15,10":
            return Self(117736, pro14, large, [Option("M3 Pro", 11, 14, [18, 36])] + m3High)
        case "Mac15,7", "Mac15,9", "Mac15,11":
            return Self(117737, pro16, large, m3High)
        case "Mac16,12":
            return Self(122209, air13, small, [.init("M4", 10, 8, [16, 24, 32]), .init("M4", 10, 10, [16, 24, 32])])
        case "Mac16,13":
            return Self(122210, air15, small, [.init("M4", 10, 10, [16, 24, 32])])
        case "Mac16,1":
            return Self(121552, pro14, standard, [.init("M4", 10, 10, [16, 24, 32])])
        case "Mac16,6", "Mac16,8":
            return Self(121553, pro14, large, [Option("M4 Pro", 12, 16, [24, 48])] + m4High)
        case "Mac16,5", "Mac16,7":
            return Self(121554, pro16, large, m4High)
        case "Mac17,2":
            return Self(125405, pro14, standard + [4000], [.init("M5", 10, 10, [16, 24, 32])])
        case "Mac17,3":
            return Self(126320, air13, standard + [4000], [.init("M5", 10, 8, [16, 24, 32]), .init("M5", 10, 10, [16, 24, 32])])
        case "Mac17,4":
            return Self(126321, air15, standard + [4000], [.init("M5", 10, 10, [16, 24, 32])])
        case "Mac17,5":
            return Self(126322, "13.0-inch · 2408 × 1506", [256, 512], [.init("A18 Pro", 6, 5, [8])])
        case "Mac17,7", "Mac17,9":
            return Self(126318, pro14, [1000, 2000, 4000, 8000], m5High14)
        case "Mac17,6", "Mac17,8":
            return Self(126319, pro16, [1000, 2000, 4000, 8000], m5High)
        case "Mac17,11", "Mac17,13":
            return Self(148301, "14.2-inch · 3024 × 1986", [1000, 2000, 4000, 8000, 16000], m5High14)
        case "Mac17,10", "Mac17,12":
            return Self(148302, "16.3-inch · 3472 × 2266", [1000, 2000, 4000, 8000, 16000], m5High)
        case "Mac18,1":
            return Self(148300, pro14, [1000, 2000, 4000], [.init("M6", 12, 12, [16, 24, 32])])
        default: return nil
        }
    }

    func comparison(chip: String?, cpu: Int?, gpu: Int?, bytes: UInt64) -> [Finding] {
        let gb: Int? = bytes > 0 && bytes % 1_073_741_824 == 0 ? Int(bytes / 1_073_741_824) : nil
        let matching = options.filter { option in
            (chip == nil || option.chip == chip) && (cpu == nil || option.cpu == cpu)
            && (gpu == nil || option.gpu == gpu) && (gb.map(option.memory.contains) ?? true)
        }
        let complete = chip != nil && cpu != nil && gpu != nil && gb != nil
        let status: Status = matching.isEmpty ? .warning : complete ? .info : .inconclusive
        let value = matching.isEmpty ? "No matching published option" : complete ? "Consistent with a listed option" : "Partial configuration"
        let detail = matching.isEmpty ?
            "Recheck chip, CPU cores, GPU cores and memory against the Apple tech sheet. A regional or custom configuration may require separate documentation." :
            "Compares the chip, physical CPU count, GPU count and RAM to published options for this chassis. Missing fields are never filled from the catalog."
        return [
            Finding("hardware.factory", .hardware, "Factory configuration cross-check", value,
                    status: status, detail: detail, source: source),
            Finding("display.factory", .display, "Apple panel specification", panel,
                    detail: "Reference for the original chassis. Verify the actual screen with the seller. Scaled mode and native resolution can differ.",
                    source: source)
        ]
    }

    func storageCheck(bytes: Int) -> Finding {
        let observed = Double(bytes) / 1_000_000_000
        let matches = storageGB.contains { abs(observed / Double($0) - 1) <= 0.1 }
        let labels = storageGB.map { $0 >= 1_000 ? "\($0 / 1_000) TB" : "\($0) GB" }.joined(separator: ", ")
        return Finding("storage.factory", .storage, "Factory storage options",
                       matches ? "Consistent with a listed capacity" : "Capacity outside the published options",
                       status: matches ? .info : .warning,
                       detail: "This chassis lists \(labels) across chip tiers. A 10% margin accommodates provisioning and units. Verify any repair or special order.",
                       source: source)
    }
}
