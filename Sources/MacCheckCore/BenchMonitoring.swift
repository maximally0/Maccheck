import Foundation
import CoreFoundation
#if os(macOS)
import Darwin
import IOKit.pwr_mgt
import CoreGraphics
import Dispatch
#endif

/// Rates use uptime, so date/time changes cannot inflate measured throughput.
enum BenchClock {
    static var seconds: Double { Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000 }
}

struct BenchCPUTicks {
    let user, system, idle, nice: UInt32

    func utilization(since previous: Self) -> Double? {
        // Each kernel counter wraps independently.
        let busy = Double(user &- previous.user) + Double(system &- previous.system) + Double(nice &- previous.nice)
        let total = busy + Double(idle &- previous.idle)
        return total > 0 ? busy * 100 / total : nil
    }
}

enum BenchThermal: Int {
    case unavailable, nominal, fair, serious, critical
    var name: String {
        switch self {
        case .unavailable: return "Unknown"
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        }
    }
}

enum BenchPressure: UInt32 {
    case unavailable = 0, normal = 1, warning = 2, critical = 4
    var name: String {
        switch self {
        case .unavailable: return "Unknown"
        case .normal: return "Normal"
        case .warning: return "Warning"
        case .critical: return "Critical"
        }
    }
}

#if os(macOS)
/// Latch brief pressure spikes even when a kernel pressure counter is unavailable.
/// This source lasts only for the current workload and writes no persistent state.
final class BenchPressureMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var event = BenchPressure.unavailable
    private let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical],
                                                                 queue: .global(qos: .userInitiated))

    init() {
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let observed = self.source.data
            self.lock.lock()
            if observed.contains(.critical) { self.event = .critical }
            else if observed.contains(.warning) && self.event != .critical { self.event = .warning }
            self.lock.unlock()
        }
        source.activate()
    }

    deinit { source.cancel() }

    func capture() -> BenchSnapshot {
        var current = BenchSnapshot.capture()
        lock.lock()
        if event.rawValue > current.pressure.rawValue { current.pressure = event }
        lock.unlock()
        return current
    }
}
#endif

/// Percent limits from the public power management API. They do not represent GHz.
struct BenchCPULimits: Equatable {
    var speed: Int?
    var scheduler: Int?
    var available: Int?

    init(_ dictionary: [String: Any] = [:]) {
        func integer(_ key: String, in range: ClosedRange<Int>) -> Int? {
            guard let number = dictionary[key] as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID(),
                  let value = Int(number.stringValue), range.contains(value) else { return nil }
            return value
        }
        speed = integer("CPU_Speed_Limit", in: 0...100)
        scheduler = integer("CPU_Scheduler_Limit", in: 0...100)
        available = integer("CPU_Available_CPUs", in: 1...4096)
    }

    var restricted: Bool { (speed ?? 100) < 100 || (scheduler ?? 100) < 100 }

    static func capture() -> Self {
        #if os(macOS)
        var raw: Unmanaged<CFDictionary>?
        let result = IOPMCopyCPUPowerStatus(&raw)
        if let dictionary = raw?.takeRetainedValue() as? [String: Any], result == 0 {
            return Self(dictionary)
        }
        #endif
        return Self()
    }
}

/// Only allowlisted values from the same parser used for the initial thermal scan.
struct BenchSensorSample {
    var cpuC: Double?
    var gpuC: Double?
    var fanRPM: Double?
    var smcCPU: Double?
    var smcGPU: Double?
    var smcRPM: Double?

    init(_ readings: [Finding]) {
        func peak(_ id: String, range: ClosedRange<Double>) -> Double? {
            readings.first { $0.id == id && !$0.sensitive && $0.status != .unsupported }?
                .samples.filter { range.contains($0) }.max()
        }
        cpuC = peak("thermal.sensor.cpu", range: 1...130)
        gpuC = peak("thermal.sensor.gpu", range: 1...130)
        fanRPM = peak("thermal.fans", range: 0...20_000)
        smcCPU = peak("thermal.smc.cpu", range: 1...130)
        smcGPU = peak("thermal.smc.gpu", range: 1...130)
        smcRPM = peak("thermal.smc.fans", range: 0...20_000)
    }

    var hasLegacy: Bool { cpuC != nil || gpuC != nil || fanRPM != nil }
    var hasSMC: Bool { smcCPU != nil || smcGPU != nil || smcRPM != nil }
    var hasValues: Bool { hasLegacy || hasSMC }
    var exceedsLimit: Bool { [cpuC, gpuC, smcCPU, smcGPU].compactMap { $0 }.contains { $0 >= 105 } }

    #if os(macOS)
    static func read(_ context: RunContext, pressure: BenchThermal) -> Self {
        let known = Self(context.prior)
        let local = LocalProbe(context: context)
        var findings = [Finding]()
        if known.hasLegacy {
            var probe = ThermalProbe(pressure: pressure.name)
            probe.sensors = local.legacySensors()
            findings += probe.findings()
        }
        // Only continue a usable reading from the explicitly selected optional probe.
        if known.hasSMC { findings += local.repeatSensorSample() }
        return Self(findings)
    }
    #endif
}

struct BenchSnapshot {
    var thermal: BenchThermal = .unavailable
    var pressure: BenchPressure = .unavailable
    var lowPower: Bool?
    var onAC: Bool?
    var charging: Bool?
    var percent: Double?
    var batteryC: Double?
    var currentMA: Double?
    var voltageMV: Double?
    var limits = BenchCPULimits()
    var sensors: BenchSensorSample?
    var displayAwake: Bool?

    var powerLabel: String { onAC.map { $0 ? "AC" : "Battery" } ?? "Unknown" }
    var lowPowerLabel: String { lowPower.map { $0 ? "On" : "Off" } ?? "Unknown" }

    var dischargeWatts: Double? {
        guard let i = currentMA, let v = voltageMV, i < 0, v > 0 else { return nil }
        let watts = -(i * v) / 1_000_000
        return watts.isFinite && watts <= 300 ? watts : nil
    }

    /// Conservative interruption thresholds for a store inspection. A stop is not a fault diagnosis.
    func checkSafety() throws {
        if thermal == .serious || thermal == .critical {
            throw BenchStop.safety("Thermal pressure reached \(thermal.name.lowercased()). Let the Mac cool before retesting.")
        }
        if sensors?.exceedsLimit == true {
            throw BenchStop.safety("An exposed CPU or GPU sensor reached the 105 °C inspection cutoff. Allow time to cool before retesting.")
        }
        if let batteryC, batteryC >= 45 {
            throw BenchStop.safety("The battery reached the 45 °C test limit. Stop using the Mac if it is hot or swollen.")
        }
        if let percent, onAC != true, (0...20).contains(percent) {
            throw BenchStop.safety("Battery at or below the 20% reserve. Connect a suitable charger before further tests.")
        }
        if pressure == .warning || pressure == .critical {
            throw BenchStop.safety("macOS reported \(pressure.name.lowercased()) memory pressure. Close other apps with permission and retry.")
        }
    }

    static func capture() -> Self {
        #if os(macOS)
        let thermal: BenchThermal
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermal = .nominal
        case .fair: thermal = .fair
        case .serious: thermal = .serious
        case .critical: thermal = .critical
        @unknown default: thermal = .unavailable
        }
        let battery = ProbeEngine.powerSample()
        return Self(thermal: thermal, pressure: BenchSystem.memoryPressure(),
                    lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, onAC: battery?.onAC,
                    charging: battery?.charging, percent: battery?.percent, batteryC: battery?.temperatureC,
                    currentMA: battery?.currentMA, voltageMV: battery?.voltageMV,
                    limits: BenchCPULimits.capture())
        #else
        return Self()
        #endif
    }
}

struct BenchMemoryStats {
    let total: UInt64
    let freeAndInactive: UInt64?
    let swapUsed: UInt64?
    let swapTotal: UInt64?
}

enum BenchSystem {
    static func displayAwake() -> Bool? {
        #if os(macOS)
        let display = CGMainDisplayID()
        guard display != kCGNullDirectDisplay else { return nil }
        return CGDisplayIsActive(display) != 0 && CGDisplayIsAsleep(display) == 0
        #else
        return nil
        #endif
    }

    static func cpuTicks() -> BenchCPUTicks? {
        #if os(macOS)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var info = host_cpu_load_info_data_t()
        let capacity = MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size
        var size = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &size)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        return BenchCPUTicks(user: ticks.0, system: ticks.1, idle: ticks.2, nice: ticks.3)
        #else
        return nil
        #endif
    }

    static func memoryPressure() -> BenchPressure {
        #if os(macOS)
        var value: UInt32 = 0
        var size = MemoryLayout.size(ofValue: value)
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &value, &size, nil, 0) == 0 {
            return BenchPressure(rawValue: value) ?? .unavailable
        }
        #endif
        return .unavailable
    }

    static func memoryStats() -> BenchMemoryStats {
        let total = ProcessInfo.processInfo.physicalMemory
        var available, used, swap: UInt64?
        #if os(macOS)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var vm = vm_statistics64_data_t()
        let capacity = MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size
        var size = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &vm) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &size)
            }
        }
        if result == KERN_SUCCESS {
            // free_count includes speculative pages. Inactive pages are potentially reclaimable.
            let pages = UInt64(vm.free_count) + UInt64(vm.inactive_count)
            available = min(total, pages * UInt64(getpagesize()))
        }
        var usage = xsw_usage()
        var bytes = MemoryLayout.size(ofValue: usage)
        if sysctlbyname("vm.swapusage", &usage, &bytes, nil, 0) == 0 {
            used = usage.xsu_used
            swap = usage.xsu_total
        }
        #endif
        return BenchMemoryStats(total: total, freeAndInactive: available, swapUsed: used, swapTotal: swap)
    }

    /// This is a declared clock on systems exposing the sysctl, not a per-core live clock.
    static func clockMHz() -> Double? {
        #if os(macOS)
        var hz: UInt64 = 0
        var size = MemoryLayout.size(ofValue: hz)
        if sysctlbyname("hw.cpufrequency", &hz, &size, nil, 0) == 0, hz > 0 {
            return Double(hz) / 1_000_000
        }
        #endif
        return nil
    }
}
