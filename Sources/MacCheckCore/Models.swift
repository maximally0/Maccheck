import Foundation

public enum MacCheckVersion {
    public static let app = "1.0.1"
    public static let reportSchema = 1
}

public enum Area: String, Codable, CaseIterable, Identifiable, Sendable {
    case hardware, battery, cpu, gpu, memory, storage, thermal, security, reliability, display, peripherals, physical
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .hardware: return "Identity"
        case .cpu: return "CPU"
        case .gpu: return "Graphics"
        case .thermal: return "Thermal behaviour"
        case .security: return "Ownership & security"
        case .physical: return "Physical condition"
        default: return rawValue.capitalized
        }
    }
    public var symbol: String {
        switch self {
        case .hardware: return "laptopcomputer"
        case .battery: return "battery.75percent"
        case .cpu: return "cpu"
        case .gpu: return "square.3.layers.3d"
        case .memory: return "memorychip"
        case .storage: return "internaldrive"
        case .thermal: return "thermometer.medium"
        case .security: return "lock.shield"
        case .reliability: return "waveform.path.ecg"
        case .display: return "display"
        case .peripherals: return "keyboard"
        case .physical: return "magnifyingglass"
        }
    }
}

public enum Status: String, Codable, CaseIterable, Sendable {
    case passed, failed, warning, untested, unsupported, inconclusive, manual, info, skipped
    public var title: String {
        switch self {
        case .manual: return "Manually verified"
        case .info: return "Observed"
        default: return rawValue.capitalized
        }
    }
    public var needsReview: Bool { self == .failed || self == .warning }
}

public enum Confidence: String, Codable, CaseIterable, Sendable { case high, medium, low }

/// A traceable observation. Only values with the sensitive flag may include a device identifier.
/// All other fields are intended for sharing and must be composed from an allowlist.
public struct Finding: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let area: Area
    public let title: String
    public let value: String
    public let status: Status
    public let detail: String
    public let source: String
    public let confidence: Confidence
    public let sensitive: Bool
    public let critical: Bool
    public let samples: [Double]

    public init(_ id: String, _ area: Area, _ title: String, _ value: String,
                status: Status = .info, detail: String = "", source: String = "",
                confidence: Confidence = .medium, sensitive: Bool = false,
                critical: Bool = false, samples: [Double] = []) {
        self.id = id
        self.area = area
        self.title = title
        self.value = value
        self.status = status
        self.detail = detail
        self.source = source
        self.confidence = confidence
        self.sensitive = sensitive
        self.critical = critical
        self.samples = samples.filter(\.isFinite)
    }
}

public struct ManualResponse: Codable, Equatable, Sendable {
    public var status: Status
    public var notes: String

    public init(status: Status = .untested, notes: String = "") {
        self.status = status
        self.notes = notes
    }
}

public enum Mode: String, Codable, CaseIterable, Identifiable, Sendable {
    case quick, standard, forensic
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .quick: return "Quick Scan"
        case .standard: return "Standard Inspection"
        case .forensic: return "Forensic Inspection"
        }
    }
    public var duration: String {
        switch self {
        case .quick: return "2–5 min"
        case .standard: return "10–20 min"
        case .forensic: return "30–45 min"
        }
    }
    public var checks: Set<Check> {
        var checks: Set<Check> = [.hardware, .security, .battery, .storageInfo, .thermal, .reliability, .connectivity]
        if self != .quick { checks.formUnion([.cpu, .gpu, .memory, .storageSpeed]) }
        if self == .forensic { checks.insert(.discharge) }
        return checks
    }
}

/// Order matters. Collect ownership and safety evidence before generating load.
public enum Check: String, Codable, CaseIterable, Identifiable, Sendable {
    case hardware, security, battery, storageInfo, thermal, reliability, connectivity, sensors, filesystem
    case cpu, gpu, memory, storageSpeed, discharge

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .hardware: return "Model & configuration"
        case .battery: return "Battery & adapter"
        case .storageInfo: return "Internal disk & SMART"
        case .security: return "Management & locks"
        case .thermal: return "Thermal state & sensors"
        case .reliability: return "Crash & shutdown indicators"
        case .connectivity: return "Connections & peripherals"
        case .sensors: return "Extra fan & temperature readings"
        case .filesystem: return "Verify startup volume"
        case .cpu: return "CPU workloads"
        case .gpu: return "Metal compute & rendering"
        case .memory: return "Memory patterns & bandwidth"
        case .storageSpeed: return "Disk read & write"
        case .discharge: return "Unplugged battery test"
        }
    }
    public var area: Area {
        switch self {
        case .hardware: return .hardware
        case .battery, .discharge: return .battery
        case .storageInfo, .filesystem, .storageSpeed: return .storage
        case .thermal, .sensors: return .thermal
        case .security: return .security
        case .reliability: return .reliability
        case .connectivity: return .peripherals
        case .cpu: return .cpu
        case .gpu: return .gpu
        case .memory: return .memory
        }
    }

    public var isWorkload: Bool {
        [.cpu, .gpu, .memory, .storageSpeed, .discharge].contains(self)
    }
    public func estimate(_ mode: Mode) -> Double {
        let long = mode == .forensic
        switch self {
        case .cpu: return long ? 420 : 90
        case .gpu: return long ? 360 : 60
        case .memory: return long ? 30 : 10
        case .storageSpeed: return long ? 18 : 8
        case .discharge: return 600
        case .filesystem: return 120
        case .battery, .thermal: return 3
        case .hardware, .storageInfo, .security: return 15
        default: return 6
        }
    }
}

public struct RunContext {
    public let mode: Mode
    public let isCancelled: () -> Bool
    public let progress: (Double, String) -> Void
    public let sample: (String, Double, String) -> Void
    public let prior: [Finding]
    public init(mode: Mode = .standard, isCancelled: @escaping () -> Bool = { false },
                progress: @escaping (Double, String) -> Void = { _, _ in },
                sample: @escaping (String, Double, String) -> Void = { _, _, _ in },
                prior: [Finding] = []) {
        self.mode = mode
        self.isCancelled = isCancelled
        self.progress = progress
        self.sample = sample
        self.prior = prior
    }
}
