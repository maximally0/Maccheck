import Foundation

enum BenchFormat {
    /// Stable metric text across machines and localizations. Raw samples are JSON numbers.
    static func number(_ value: Double, _ places: Int = 1) -> String {
        guard value.isFinite else { return "Unavailable" }
        return String(format: "%.*f", locale: Locale(identifier: "en_US_POSIX"), places, value)
    }
}

struct BenchSeries {
    let values: [Double]
    let median: Double
    let variability: Double
    let change: Double?

    init?(_ observations: [Double]) {
        guard !observations.isEmpty, observations.allSatisfy({ $0 > 0 && $0.isFinite }) else { return nil }
        values = observations
        median = Self.median(of: observations)
        let count = Double(observations.count)
        let mean = observations.reduce(0, +) / count
        let variance = observations.reduce(0.0) { $0 + pow($1 - mean, 2) } / count
        variability = sqrt(variance) * 100 / mean
        if observations.count >= 3 {
            let span = observations.count / 3
            let start = Self.median(of: Array(observations.prefix(span)))
            let end = Self.median(of: Array(observations.suffix(span)))
            change = 100 * (end - start) / start
        } else {
            change = nil
        }
    }

    private static func median(of values: [Double]) -> Double {
        let sorted = values.sorted()
        let upper = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[upper] }
        return (sorted[upper - 1] + sorted[upper]) / 2
    }

    var summary: String {
        var text = "Median of \(values.count) samples. Relative SD \(BenchFormat.number(variability))%."
        if let change {
            let sign = change > 0 ? "+" : ""
            text += " Last vs first third \(sign)\(BenchFormat.number(change))%."
        }
        return text
    }
}

/// An exact match prevents comparing, for example, a different SSD size or a fanless Air with a Pro.
/// Future data must come from the same MacCheck workload, release build and protocol.
struct BenchConfiguration: Equatable, Codable {
    let benchmarkVersion: String
    let mode: String
    let model: String
    let chip: String
    let architecture: String
    let cpuCores: String
    let performanceCores: String
    let efficiencyCores: String
    let activeThreads: Int
    let gpuCores: String
    let selectedGPU: String?
    let memory: String
    let storage: String
    let cooling: String
    let power: String
    let lowPowerMode: String
    let thermal: String
    let os: String
    let build: String
    let background: String

    init?(context: RunContext, initial: BenchSnapshot, backgroundCPU: Double?, selectedGPU: String?) {
        guard let backgroundCPU, (0...100).contains(backgroundCPU),
              initial.thermal != .unavailable, initial.onAC != nil, initial.lowPower != nil else { return nil }
        func value(_ id: String) -> String? {
            let observations = context.prior.filter {
                $0.id == id && !$0.sensitive && ($0.status == .info || $0.status == .passed) && !$0.value.isEmpty
            }
            return observations.count == 1 ? observations[0].value : nil
        }
        guard let model = value("hardware.identifier"), let chip = value("hardware.chip"),
              let architecture = value("hardware.architecture"), let cpu = value("hardware.cpu"),
              let memory = value("hardware.memory"), let storage = value("storage.capacity"),
              let cooling = value("hardware.cooling"), let os = value("hardware.os"),
              let build = value("hardware.build") else { return nil }

        let intel = architecture == "x86_64"
        guard let performance = intel ? "n/a" : value("hardware.performance"),
              let efficiency = intel ? "n/a" : value("hardware.efficiency"),
              let gpu = intel ? "n/a" : value("hardware.gpu") else { return nil }

        benchmarkVersion = BenchmarkEngine.version
        mode = context.mode.rawValue
        self.model = model
        self.chip = chip
        self.architecture = architecture
        cpuCores = cpu
        performanceCores = performance
        efficiencyCores = efficiency
        activeThreads = ProcessInfo.processInfo.activeProcessorCount
        gpuCores = gpu
        self.selectedGPU = selectedGPU
        self.memory = memory
        self.storage = storage
        self.cooling = cooling
        power = initial.powerLabel
        lowPowerMode = initial.lowPowerLabel
        thermal = initial.thermal.name
        self.os = os
        self.build = build
        background = backgroundCPU <= 20 ? "Idle (≤20%)" : "Busy"
    }
}

/// The lower bound is an empirical tenth percentile from the cited source, not a guessed tolerance.
struct BenchReference: Codable {
    let configuration: BenchConfiguration
    let metric: String
    let unit: String
    let machines: Int
    let median: Double
    let tenthPercentile: Double
    let source: URL

    var isUsable: Bool {
        machines >= 20 && median.isFinite && tenthPercentile.isFinite && median >= tenthPercentile &&
        tenthPercentile > 0 && source.scheme == "https" && source.host?.isEmpty == false
    }
}

struct BenchDatabase {
    static let schema = 1
    static let revision = "1.0"
    // No audited, equivalent MacCheck runs with redistribution permission at launch.
    // See docs/benchmarks.md before submitting a reference.
    static let bundled = Self(records: [])

    let records: [BenchReference]

    func comparison(for id: String, area: Area, title: String, unit: String, observed: Double,
                    configuration: BenchConfiguration?, stable: Bool, optimized: Bool) -> Finding {
        let source = "MacCheck reference database \(Self.revision)"
        func unavailable(_ why: String) -> Finding {
            Finding("\(id).comparison", area, "\(title) comparison", "Unavailable",
                    status: .inconclusive, detail: why, source: source, confidence: .low)
        }
        guard !records.isEmpty else {
            return unavailable("No verified reference cohort for MacCheck \(BenchmarkEngine.version). Use the measured result only.")
        }
        guard optimized, stable, let config = configuration, config.background != "Busy",
              config.thermal == "Nominal", config.lowPowerMode == "Off", observed.isFinite, observed > 0 else {
            return unavailable("Missing configuration, busy system, power saving, thermal pressure or changing conditions.")
        }
        let matching = records.filter { $0.metric == id && $0.unit == unit && $0.configuration == config && $0.isUsable }
        guard matching.count == 1, let record = matching.first else {
            return unavailable("No single qualified cohort with the exact hardware, OS build and test conditions.")
        }
        let below = observed < record.tenthPercentile
        let ratio = BenchFormat.number(100 * observed / record.median)
        let detail = "Median \(BenchFormat.number(record.median, 2)) \(unit), n = \(record.machines) machines. " +
            (below ? "Below the 10th percentile. Retest after cooling and closing other apps. This alone cannot prove a defect."
                   : "Results vary with background tasks, temperature and power.")
        return Finding("\(id).comparison", area, "\(title) comparison", "\(ratio)% of reference median",
                       status: below ? .warning : .info, detail: detail, source: record.source.absoluteString)
    }
}
