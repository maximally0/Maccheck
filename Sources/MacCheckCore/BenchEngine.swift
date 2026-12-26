import Foundation

public enum BenchmarkEngine {
    /// Increment this whenever an algorithm, unit, test profile or timing boundary changes.
    public static let version = "1.0.0"

    /// Synchronous and intended for a single background worker. No work outlives a successful run.
    public static func run(_ check: Check, context: RunContext) -> [Finding] {
        guard check.isWorkload else { return [] }
        #if os(macOS)
        let monitor = BenchPressureMonitor()
        let hasSensors = BenchSensorSample(context.prior).hasValues
        var nextSensorTime = 0.0
        let session = BenchSession(check, context: context, capture: {
            var snapshot = monitor.capture()
            if check == .discharge { snapshot.displayAwake = BenchSystem.displayAwake() }
            if hasSensors && BenchClock.seconds >= nextSensorTime {
                nextSensorTime = BenchClock.seconds + 5
                snapshot.sensors = BenchSensorSample.read(context, pressure: snapshot.thermal)
            }
            return snapshot
        })
        return session.run {
            switch check {
            case .cpu: try BenchCPU.run(session)
            case .gpu: try BenchGPU.run(session)
            case .memory: try BenchMemory.run(session)
            case .storageSpeed: try BenchStorage.run(session)
            case .discharge: try BenchDischarge.run(session)
            default: break
            }
        }
        #else
        return [Finding("\(check.rawValue).platform", check.area, check.title, "Requires macOS", status: .unsupported)]
        #endif
    }
}

enum BenchStop: Error {
    case cancelled
    case safety(String)
    case mismatch(String)
    case unsupported(String)
    case inconclusive(String)
    case io(String, Int32)

    func finding(for check: Check) -> Finding {
        let status: Status
        let title: String
        let detail: String
        let critical: Bool
        switch self {
        case .cancelled:
            (status, title, detail, critical) = (.inconclusive, "Cancelled", "Only completed measurements are included.", false)
        case .safety(let reason):
            (status, title, detail, critical) = (.warning, "Safety stop", reason, true)
        case .mismatch(let test):
            (status, title, detail, critical) = (.failed, "Verification mismatch",
                "\(test) returned unexpected data. Stop testing. Repeat after restart and run Apple Diagnostics before purchase.", true)
        case .unsupported(let reason):
            (status, title, detail, critical) = (.unsupported, "Unavailable", reason, false)
        case .inconclusive(let reason):
            (status, title, detail, critical) = (.inconclusive, "Incomplete", reason, false)
        case .io(let operation, let code):
            // A read/write error warrants a stop. A full filesystem alone is not evidence of faulty hardware.
            let fault = code == EIO
            (status, title, detail, critical) = (fault ? .warning : .inconclusive, "File test interrupted",
                "The temporary file operation \(operation) returned system error \(code). Check free space and disk health.", fault)
        }
        return Finding("\(check.rawValue).stop", check.area, check.title, title, status: status,
                       detail: detail, source: "MacCheck \(BenchmarkEngine.version)", critical: critical)
    }
}

/// Owned by the worker running one check. Worker queues never mutate this object concurrently.
final class BenchSession {
    let check: Check
    let context: RunContext
    let source = "MacCheck \(BenchmarkEngine.version)"
    let capture: () -> BenchSnapshot
    var findings = [Finding]()
    var selectedGPU: String?
    private(set) var initial = BenchSnapshot()
    private(set) var latest = BenchSnapshot()
    private(set) var peakThermal = BenchThermal.unavailable
    private(set) var conditionsChanged = false
    private(set) var displaySlept = false
    private(set) var backgroundCPU: Double?
    private var nextCapture = 0.0
    private var nextProgress = 0.0
    private var previousTicks: BenchCPUTicks?
    private var cpuLoads = [Double]()
    private var cpuLimits = [BenchCPULimits]()
    private var thermalStates = [BenchThermal]()
    private var sensors = [BenchSensorSample]()
    private var batteryTemperatures = [Double]()
    private var deadline = Double.infinity
    private var started = false
    private var completed = false
    var extended: Bool { context.mode == .forensic }

    init(_ check: Check, context: RunContext, capture: @escaping () -> BenchSnapshot = BenchSnapshot.capture) {
        self.check = check
        self.context = context
        self.capture = capture
    }

    func run(preflightSeconds: Double = 0.45, _ body: () throws -> Void) -> [Finding] {
        do {
            guard !ScanPlan.shouldStop(after: context.prior) else {
                throw BenchStop.inconclusive("Resolve earlier hardware or safety findings before applying load.")
            }
            context.progress(0, "Checking test conditions")
            deadline = BenchClock.seconds + max(60, 1.5 * check.estimate(context.mode) + 15)
            try poll(force: true)
            if check != .discharge && preflightSeconds > 0 {
                let ticks = BenchSystem.cpuTicks()
                Thread.sleep(forTimeInterval: preflightSeconds)
                previousTicks = BenchSystem.cpuTicks()
                if let ticks { backgroundCPU = previousTicks?.utilization(since: ticks) }
                try poll()
            }
            try body()
            try poll(force: true)
            completed = true
            context.progress(1, check.title)
        } catch let stop as BenchStop {
            findings.append(stop.finding(for: check))
        } catch {
            // Never include system error text, which can contain user paths or device identifiers.
            findings.append(BenchStop.inconclusive("Could not complete this test.").finding(for: check))
        }
        if started { appendEnvironment() }
        return findings
    }

    /// Cheap cancellation check per batch with independently rate-limited sensor polling.
    func poll(force: Bool = false) throws {
        if context.isCancelled() { throw BenchStop.cancelled }
        let now = BenchClock.seconds
        if now >= deadline { throw BenchStop.safety("The test exceeded its time limit. Let the system settle before trying again.") }
        if !force && now < nextCapture { return }
        nextCapture = now + 1
        latest = capture()
        if !started {
            initial = latest
            started = true
        }
        if latest.thermal.rawValue > peakThermal.rawValue { peakThermal = latest.thermal }
        if latest.displayAwake == false { displaySlept = true }
        if latest.thermal != initial.thermal || latest.onAC != initial.onAC ||
            latest.lowPower != initial.lowPower || latest.pressure != initial.pressure ||
            latest.limits != initial.limits {
            conditionsChanged = true
        }
        if let temp = latest.batteryC, temp.isFinite { batteryTemperatures.append(temp) }
        cpuLimits.append(latest.limits)
        thermalStates.append(latest.thermal)
        if let sample = latest.sensors, sample.hasValues { sensors.append(sample) }
        try latest.checkSafety()
        if check != .discharge {
            let ticks = BenchSystem.cpuTicks()
            if let previousTicks, let usage = ticks?.utilization(since: previousTicks) {
                cpuLoads.append(usage)
            }
            previousTicks = ticks
        }
    }

    func progress(_ fraction: Double, _ detail: String) {
        let now = BenchClock.seconds
        if now >= nextProgress || fraction >= 1 {
            nextProgress = now + 0.15
            context.progress(min(max(fraction, 0), 1), detail)
        }
    }

    func sample(_ title: String, _ value: Double, _ unit: String) {
        if value.isFinite { context.sample(title, value, unit) }
    }

    /// An interrupted phase may have finished several validated sampling windows.
    /// Preserve only those windows, separately from full metrics and reference comparisons.
    func partial(_ id: String, _ title: String, _ unit: String, _ values: [Double]) {
        guard !values.isEmpty, !findings.contains(where: { $0.id == id }),
              let data = BenchSeries(values) else { return }
        let quantity = values.count == 1 ? "1 sample" : "\(values.count) samples"
        let detail = "Median of completed, verified samples before the test stopped. Excluded from comparisons."
        findings.append(Finding("\(id).partial", check.area, "\(title) (partial)",
                                "\(BenchFormat.number(data.median, 2)) \(unit) · \(quantity)",
                                status: .inconclusive, detail: detail, source: source,
                                confidence: .low, samples: values))
    }

    /// Record raw results even when no equivalent published measurements exist.
    func metric(_ id: String, _ title: String, _ unit: String, _ values: [Double], method: String,
                workingSetBytes: Int? = nil) throws {
        guard let data = BenchSeries(values) else { throw BenchStop.inconclusive("Invalid or missing throughput samples.") }
        let config = BenchConfiguration(context: context, initial: initial, backgroundCPU: backgroundCPU,
                                        selectedGPU: selectedGPU, workingSetBytes: workingSetBytes)
        let investigate = data.unexplainedDecline(initial: initial, backgroundCPU: backgroundCPU,
                                                  cooling: config?.cooling, changed: conditionsChanged)
        var detail = method + " " + data.summary
        if data.hasSustainedDecline {
            detail += " A sustained drop may reflect cooling, power management or other apps. Retest after cooling on AC."
        }
        findings.append(Finding(id, check.area, title, "\(BenchFormat.number(data.median, 2)) \(unit)",
                                status: investigate ? .warning : .info, detail: detail,
                                source: source, samples: values))
        #if DEBUG
        let optimized = false
        #else
        let optimized = true
        #endif
        findings.append(BenchDatabase.bundled.comparison(for: id, area: check.area, title: title, unit: unit,
                                                         observed: data.median, configuration: config,
                                                         stable: !conditionsChanged && !initial.limits.restricted, optimized: optimized))
    }

    private func appendEnvironment() {
        let prefix = check.rawValue
        let background = backgroundCPU.map { BenchFormat.number($0) + "%" } ?? "unknown"
        let contextText = "\(initial.powerLabel) · Low Power Mode \(initial.lowPowerLabel) · pre-test CPU \(background)"
        var detail = "Power saving and other activity can lower throughput. Pre-test CPU is a brief system-wide sample."
        if conditionsChanged { detail += " Test conditions changed during this run." }
        findings.append(Finding("\(prefix).context", check.area, "Conditions for \(check.title)", contextText,
                                detail: detail, source: "ProcessInfo, IOKit and Mach host statistics"))
        if !cpuLoads.isEmpty {
            let mean = cpuLoads.reduce(0, +) / Double(cpuLoads.count)
            let id = check == .cpu ? "cpu.utilization" : "\(prefix).systemcpu"
            findings.append(Finding(id, check.area, "System CPU during \(check.title)",
                                    "\(BenchFormat.number(mean))% mean", detail: "All processes and cores combined.",
                                    source: "Mach CPU tick deltas", samples: cpuLoads))
        }
        if check == .cpu || check == .gpu {
            let policies: [(String, String, [Int])] = [
                ("speed", "CPU speed limit", cpuLimits.compactMap(\.speed)),
                ("scheduler", "CPU scheduling limit", cpuLimits.compactMap(\.scheduler)),
                ("available", "CPUs available", cpuLimits.compactMap(\.available))
            ]
            for (key, title, values) in policies {
                guard let low = values.min() else { continue }
                let unit = key == "available" ? "" : "%"
                var detail = "Lowest reported policy limit. Power source, Low Power Mode or heat can restrict the CPU. Actual core frequencies may differ."
                let limited = key != "available" && low < 100
                if limited {
                    let overlap = zip(cpuLimits, thermalStates).contains { limits, state in
                        let value = key == "speed" ? limits.speed : limits.scheduler
                        return (value ?? 100) < 100 && state.rawValue >= BenchThermal.fair.rawValue
                    }
                    if overlap {
                        detail += " A CPU limit coincided with elevated thermal pressure. Thermal throttling is possible. Let the Mac cool and retest."
                    }
                }
                let investigate = limited && initial.onAC == true && initial.lowPower == false && !conditionsChanged
                findings.append(Finding("thermal.\(prefix).\(key)", .thermal, "\(title) during \(check.title)",
                                        "\(low)\(unit) minimum", status: investigate ? .warning : .info,
                                        detail: detail, source: "IOPMCopyCPUPowerStatus", samples: values.map(Double.init)))
            }
            if policies.allSatisfy({ $0.2.isEmpty }) {
                findings.append(Finding("thermal.\(prefix).limits", .thermal, "CPU limits during \(check.title)",
                                        "Not exposed", status: .unsupported,
                                        detail: "Review system thermal pressure and throughput trends.", source: "IOPMCopyCPUPowerStatus"))
            }
        }
        let pressure = thermalStates.filter { $0 != .unavailable }.map { Double($0.rawValue - 1) }
        let thermalDetail = "Pressure is system-wide. It cannot prove clock throttling. Fanless MacBook Air models may slow under sustained load." +
            (pressure.isEmpty ? "" : " Sample codes are 0 nominal, 1 fair, 2 serious and 3 critical. Unknown samples are omitted.")
        let value = "Start \(initial.thermal.name) · peak \(peakThermal.name)"
        findings.append(Finding("thermal.\(prefix)", .thermal, "Pressure during \(check.title)", value,
                                status: peakThermal.rawValue >= BenchThermal.serious.rawValue ? .warning :
                                    (peakThermal == .unavailable ? .unsupported : (completed ? .passed : .inconclusive)),
                                detail: thermalDetail, source: "ProcessInfo.thermalState", samples: pressure))
        let readings: [(String, String, String, [Double])] = [
            ("cpu", "CPU temperature", "°C", sensors.compactMap(\.cpuC)),
            ("gpu", "GPU temperature", "°C", sensors.compactMap(\.gpuC)),
            ("fans", "Fan speed", "rpm", sensors.compactMap(\.fanRPM)),
            ("smc.cpu", "Mapped CPU temperature", "°C", sensors.compactMap(\.smcCPU)),
            ("smc.gpu", "Mapped GPU temperature", "°C", sensors.compactMap(\.smcGPU)),
            ("smc.fans", "Mapped fan speed", "rpm", sensors.compactMap(\.smcRPM))
        ]
        for (key, title, unit, values) in readings {
            guard let peak = values.max() else { continue }
            let value = "\(BenchFormat.number(peak, unit == "rpm" ? 0 : 1)) \(unit) peak"
            let smc = key.hasPrefix("smc.")
            let detail = smc ? "Optional read-only AppleSMC samples. Sensor mapping is model-dependent and approximate." :
                "Legacy sensor location varies by model."
            findings.append(Finding("thermal.\(prefix).peak.\(key)", .thermal, "\(title) during \(check.title)", value,
                                    detail: "Highest exposed reading per sample, at most once every five seconds. " + detail,
                                    source: smc ? "Optional AppleSMC" : "I/O Registry · IOHWSensor",
                                    confidence: .low, samples: values))
        }
        if let maxC = batteryTemperatures.max() {
            findings.append(Finding("thermal.\(prefix).battery", .thermal, "Battery peak during \(check.title)",
                                    "\(BenchFormat.number(maxC)) °C", source: "Battery controller",
                                    samples: batteryTemperatures))
        }
    }
}
