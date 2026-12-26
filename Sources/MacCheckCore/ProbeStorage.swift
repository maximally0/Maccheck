import Foundation
#if os(macOS)
import ProbeSMART
#endif

/// Two sources can expose the same NVMe health data. Prefer diskutil's named
/// properties. If absent, try the read-only log page 02h plug-in. A counter
/// must fit its full width, including the high word, before reporting a value.
struct NVMeProbe {
    private enum Counter: Int, CaseIterable {
        case read = 32, written = 48, busy = 96, cycles = 112, hours = 128
        case unsafe = 144, media = 160, errors = 176

        var name: String {
            switch self {
            case .read: return "DATA_UNITS_READ"
            case .written: return "DATA_UNITS_WRITTEN"
            case .busy: return "CONTROLLER_BUSY_TIME"
            case .cycles: return "POWER_CYCLES"
            case .hours: return "POWER_ON_HOURS"
            case .unsafe: return "UNSAFE_SHUTDOWNS"
            case .media: return "MEDIA_ERRORS"
            case .errors: return "NUM_ERROR_INFO_LOG_ENTRIES"
            }
        }
    }

    private let source: String
    private let flags: Int?
    private let kelvin: Int?
    private let spare: Int?
    private let threshold: Int?
    private let used: Int?
    private var counts: [Counter: UInt64] = [:]
    private var mediaIncomplete = false
    private var hotMinutes: UInt32?

    init?(_ page: [UInt8]) {
        guard page.count == 512, page.contains(where: { $0 != 0 }),
              page.contains(where: { $0 != 255 }), page[3] <= 100, page[4] <= 100 else { return nil }
        source = "NVMe · SMART health log 02h"
        flags = Int(page[0])
        kelvin = Int(page[1]) + (Int(page[2]) << 8)
        spare = Int(page[3])
        threshold = Int(page[4])
        used = Int(page[5])
        for field in Counter.allCases {
            let offset = field.rawValue
            if page[(offset + 8)..<(offset + 16)].allSatisfy({ $0 == 0 }) {
                counts[field] = page[offset..<(offset + 8)].reversed().reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
            } else if field == .media {
                mediaIncomplete = true
            }
        }
        hotMinutes = page[196..<200].reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    init?(diskutil info: ProbeMap) {
        let data = ProbeValue.map(info["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"])
        guard !data.isEmpty, ProbeValue.bool(info["SolidState"]) == true else { return nil }
        source = "diskutil · device-specific SMART fields"
        flags = ProbeValue.int(data["CRITICAL_WARNING"], in: 0...255)
        kelvin = ProbeValue.int(data["TEMPERATURE"], in: 250...423)
        spare = ProbeValue.int(data["AVAILABLE_SPARE"], in: 0...100)
        threshold = ProbeValue.int(data["AVAILABLE_SPARE_THRESHOLD"], in: 0...100)
        used = ProbeValue.int(data["PERCENTAGE_USED"], in: 0...255)
        for field in Counter.allCases {
            let low = data[field.name + "_0"]
            let high = data[field.name + "_1"]
            if let n = ProbeValue.number(low).flatMap({ UInt64($0.stringValue) }),
               ProbeValue.int(high, in: 0...0) == 0 {
                counts[field] = n
            } else if field == .media, low != nil || high != nil {
                mediaIncomplete = true
            }
        }
        // A generic temperature may be in a different unit. Require at least
        // one recognizable NVMe metric as well before using this dictionary.
        guard flags != nil || used != nil || spare != nil || !counts.isEmpty || mediaIncomplete else { return nil }
    }

    func findings() -> [Finding] {
        var result = [Finding]()
        if let flags {
            let labels = ["low spare", "temperature", "degraded reliability", "read-only medium",
                          "volatile backup failure", "persistent memory", "reserved flag 6", "reserved flag 7"]
            let issues = labels.enumerated().compactMap { index, label in (flags & (1 << index)) == 0 ? nil : label }
            let hasAlert = !issues.isEmpty
            result.append(Finding("storage.nvmecritical", .storage, "NVMe critical warning", hasAlert ? issues.joined(separator: ", ") : "No flags reported",
                                  status: hasAlert ? .failed : .passed,
                                  detail: hasAlert ? "Stop disk tests. Seek professional diagnostics before buying." : "No current controller warning. Failures can occur without advance notice.",
                                  source: source, confidence: .high, critical: hasAlert))
        }
        if let used {
            result.append(Finding("storage.wear", .storage, "Estimated SSD endurance used", "\(used)%",
                                  status: used >= 100 ? .warning : .info,
                                  detail: "Controller estimate. Values can exceed 100%. This does not predict a failure date.", source: source))
        }
        if let spare {
            let low = threshold.map { spare < $0 } ?? false
            result.append(Finding("storage.spare", .storage, "Available SSD spare", "\(spare)%",
                                  status: low ? .warning : .info,
                                  detail: threshold.map { "Controller warning threshold \($0)%." } ?? "No warning threshold reported.",
                                  source: source, critical: low))
        }
        if let kelvin, (250...423).contains(kelvin) {
            result.append(Finding("storage.temperature", .storage, "SSD composite temperature",
                                  "\(ProbeValue.decimal(Double(kelvin) - 273.15)) °C", source: source))
        }
        if let hotMinutes, hotMinutes > 0 {
            result.append(Finding("storage.hotminutes", .storage, "SSD critical temperature history", "\(hotMinutes) min",
                                  status: .warning, detail: "Lifetime time at or above the controller's critical temperature. This does not identify the most recent incident.",
                                  source: source))
        }
        for (field, id, label) in [(Counter.read, "read", "Lifetime host reads"), (.written, "written", "Lifetime host writes")] {
            if let units = counts[field] {
                let tb = Double(units) * 512_000 / 1_000_000_000_000
                result.append(Finding("storage.\(id)", .storage, label, "\(ProbeValue.decimal(tb, 3)) TB",
                                      detail: "NVMe data units of 512,000 bytes, rounded by the controller.", source: source))
            }
        }
        if let busy = counts[.busy], busy > 0 {
            result.append(Finding("storage.busy", .storage, "Controller busy time", "\(busy) min",
                                  detail: "Cumulative minutes with outstanding I/O commands.", source: source))
        }
        if let cycles = counts[.cycles] {
            result.append(Finding("storage.powercycles", .storage, "SSD power cycles", "\(cycles)", source: source))
        }
        if let hours = counts[.hours] {
            result.append(Finding("storage.hours", .storage, "SSD power-on hours", "\(hours) h",
                                  detail: "Controller power states can exclude sleep and idle time. This cannot establish the Mac's age.", source: source))
        }
        if let unsafe = counts[.unsafe] {
            result.append(Finding("reliability.unsafe", .reliability, "SSD unsafe shutdowns", "\(unsafe)",
                                  detail: "Lifetime count of power losses without shutdown notification. It cannot establish recency or cause.", source: source))
        }
        if let errors = counts[.media] {
            result.append(Finding("storage.mediaerrors", .storage, "Media and integrity errors", "\(errors)",
                                  status: errors > 0 ? .warning : .info,
                                  detail: errors > 0 ? "Unrecovered errors have been logged. Pause testing and request a professional assessment." :
                                    "A zero controller counter cannot exclude all faults.", source: source, critical: errors > 0))
        } else if mediaIncomplete {
            result.append(Finding("storage.mediaerrors", .storage, "Media and integrity errors", "Incomplete or out-of-range counter",
                                  status: .inconclusive, detail: "Confirm the drive's health independently before applying further load.", source: source, critical: true))
        }
        if let entries = counts[.errors] {
            result.append(Finding("storage.errorlog", .storage, "Controller error log entries", "\(entries)",
                                  detail: "May include rejected commands as well as faults. Review critical warnings and media errors separately.", source: source))
        }
        return result
    }
}

struct StorageProbe {
    static func diskIDs(_ list: ProbeMap) -> [String] {
        let names = list["WholeDisks"] as? [String] ??
            ProbeValue.rows(list["AllDisksAndPartitions"]).compactMap { $0["DeviceIdentifier"] as? String }
        var seen = Set<String>()
        return names.compactMap { ProbeValue.token($0, #"disk[0-9]{1,4}"#) }.filter { seen.insert($0).inserted }
    }

    static func isInternalPhysical(_ info: ProbeMap, requested: String, listedAsPhysical: Bool = false) -> Bool {
        guard ProbeValue.token(requested, #"disk[0-9]{1,4}"#) != nil,
              info["DeviceIdentifier"] as? String == requested, ProbeValue.bool(info["Internal"]) == true,
              ProbeValue.bool(info["WholeDisk"] ?? info["Whole"]) == true,
              !["RemovableMedia", "Removable", "RemovableMediaOrExternalDevice", "Ejectable", "SystemImage",
                "PartitionMapPartition", "RAIDMaster", "RAIDSlice"].contains(where: { ProbeValue.bool(info[$0]) == true })
        else { return false }
        let kind = ProbeValue.text(info["VirtualOrPhysical"])?.lowercased()
        if kind == "physical" { return true }
        // Some Apple Fabric SSDs carry "Unknown" even in the filtered list.
        // Require independent evidence of a non-removable internal whole SSD.
        return kind == "unknown" && listedAsPhysical && info["ParentWholeDisk"] as? String == requested
            && info["BusProtocol"] as? String == "Apple Fabric"
            && info["Content"] as? String == "GUID_partition_scheme"
            && ProbeValue.bool(info["SolidState"]) == true
            && ProbeValue.bool(info["RemovableMedia"]) == false && ProbeValue.bool(info["Ejectable"]) == false
    }

    static func canVerify(_ info: ProbeMap) -> Bool {
        ProbeValue.bool(info["Internal"]) == true && ProbeValue.text(info["MountPoint"]) == "/"
            && ProbeValue.text(info["FilesystemType"])?.lowercased() == "apfs"
    }

    static func verification(_ text: String?) -> Finding {
        let codes = text?.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespaces).lowercased()
        }.filter { $0.hasPrefix("file system check exit code") } ?? []
        let completed = codes == ["file system check exit code is 0"]
        return Finding("storage.filesystem", .storage, "Startup volume verification", completed ? "Exit code 0" : "Not confirmed",
                       status: completed ? .passed : .inconclusive,
                       detail: completed ? "A read-only live check completed. This does not inspect every volume or establish hardware health." :
                        "Check may have been interrupted, unsupported, localized or found an issue. Ask the seller to review Disk Utility before paying.",
                       source: "diskutil verifyVolume /", confidence: completed ? .medium : .low)
    }

    let info: ProbeMap
    var smart: NVMeProbe?
    var modelID: String?

    init(info: ProbeMap) {
        self.info = info
        smart = NVMeProbe(diskutil: info)
    }

    func findings() -> [Finding] {
        let source = "diskutil · internal physical disk"
        var result: [Finding] = []
        if let size = ProbeValue.int(info["TotalSize"] ?? info["Size"] ?? info["DiskSize"] ?? info["IOKitSize"], in: 1_000_000_000...100_000_000_000_000) {
            let gb = Double(size) / 1_000_000_000
            result.append(Finding("storage.capacity", .storage, "Internal disk capacity", "\(ProbeValue.decimal(gb)) GB",
                                  detail: "\(size) bytes before partitioning. Manufacturer labels and usable capacity may differ.",
                                  source: source, confidence: .high))
            if let modelID, let spec = FactorySpec.lookup(modelID) {
                result.append(spec.storageCheck(bytes: size))
            }
        } else {
            result.append(Finding("storage.capacity", .storage, "Internal disk capacity", "Not determined", status: .inconclusive, source: source))
        }
        if let ssd = ProbeValue.bool(info["SolidState"]) {
            result.append(Finding("storage.medium", .storage, "Solid-state disk", ssd ? "Yes" : "No", source: source))
        }
        if let bus = ProbeValue.token(info["BusProtocol"], "PCI-Express|PCIe|NVMe|SATA|ATA|Apple Fabric|Apple Embedded Storage|USB|SAS") {
            result.append(Finding("storage.bus", .storage, "Storage interface", bus, source: source))
        }
        if let model = ProbeValue.token(info["MediaName"], #"APPLE SSD [A-Z0-9]{2,16}(?: Media)?"#) {
            result.append(Finding("storage.model", .storage, "Reported Apple SSD model", model, source: source))
        }
        let state = ProbeValue.text(info["SMARTStatus"])?.lowercased()
        let failed = state == "failing" || state == "failed"
        let verified = state == "verified"
        result.append(Finding("storage.smart", .storage, "SMART summary", failed ? "Failing" : verified ? "Verified" : "Not exposed",
                              status: failed ? .failed : verified ? .passed : .unsupported,
                              detail: failed ? "Stop testing. The drive reports failure." : "A verified summary cannot rule out wear, data loss or an intermittent fault.",
                              source: source, confidence: .medium, critical: failed))
        if let smart { result += smart.findings() }
        if !result.contains(where: { $0.id == "storage.wear" }) {
            result.append(Finding("storage.wear", .storage, "NVMe wear estimate", "Unavailable", status: .unsupported,
                                  detail: "The drive or macOS did not return a usable wear estimate. Missing wear data is not a clean bill of health.",
                                  source: "diskutil or IOKit · NVMe SMART", confidence: .low))
        }
        return result
    }
}

#if os(macOS)
extension LocalProbe {
    func storage() -> [Finding] {
        context.progress(0.1, "Locating the internal physical drive")
        let list = ProbeValue.plist(run("/usr/sbin/diskutil", ["list", "-plist", "internal", "physical"]))
        let disks = StorageProbe.diskIDs(list)
        var eligible: [(String, ProbeMap)] = []
        context.progress(0.35, "Checking disk identity and capacity")
        if disks.count <= 8 {
            for disk in disks {
                let info = ProbeValue.plist(run("/usr/sbin/diskutil", ["info", "-plist", disk]))
                if StorageProbe.isInternalPhysical(info, requested: disk, listedAsPhysical: true) { eligible.append((disk, info)) }
            }
        }
        // Never sum APFS containers, volumes, snapshots, or multiple physical stores.
        guard eligible.count == 1, let (disk, info) = eligible.first else {
            return [Finding("storage.capacity", .storage, "Internal disk capacity", "Could not isolate a single physical disk",
                            status: .inconclusive, detail: "Use Disk Utility → View → Show All Devices and inspect the internal physical drive.",
                            source: "diskutil list + info", confidence: .low)]
        }
        var probe = StorageProbe(info: info)
        probe.modelID = context.prior.first { $0.id == "hardware.identifier" }?.value ?? Self.sysText("hw.model")
        context.progress(0.8, "Reading drive health information")
        if probe.smart == nil, !context.isCancelled(), ProbeValue.bool(info["SolidState"]) == true,
           !["failed", "failing"].contains(ProbeValue.text(info["SMARTStatus"])?.lowercased() ?? "") {
            var page = [UInt8](repeating: 0, count: 512)
            let ok = disk.withCString { name in
                page.withUnsafeMutableBufferPointer { bytes in mc_copy_nvme_health(name, bytes.baseAddress, bytes.count) }
            }
            if ok { probe.smart = NVMeProbe(page) }
        }
        var result = probe.findings()
        // A filesystem-level free-space value, kept distinct from the raw disk size.
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        if let free = try? root.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity, free >= 0 {
            result.append(Finding("storage.startupfree", .storage, "Startup volume free space",
                                  "\(ProbeValue.decimal(Double(free) / 1_000_000_000)) GB",
                                  detail: "Snapshot of the current startup filesystem. Space can be shared across APFS volumes or consumed by snapshots.",
                                  source: "Foundation · volumeAvailableCapacity"))
        }
        return result
    }

    func filesystem() -> [Finding] {
        context.progress(0.05, "Confirming the internal APFS startup volume")
        let info = ProbeValue.plist(run("/usr/sbin/diskutil", ["info", "-plist", "/"]))
        guard StorageProbe.canVerify(info) else {
            return [Finding("storage.filesystem", .storage, "Startup volume verification", "Skipped for safety", status: .unsupported,
                            detail: "A mounted internal APFS startup volume could not be confirmed.", source: "diskutil info /")]
        }
        context.progress(0.2, "Verifying the mounted startup volume without repairs")
        return [StorageProbe.verification(output("/usr/sbin/diskutil", ["verifyVolume", "/"], seconds: 180))]
    }
}
#endif
