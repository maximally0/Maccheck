import Foundation
#if os(macOS)
import ProbeSMART
#endif

/// Parse NVMe SMART / Health Information log page 02h as bytes. Never load
/// unaligned counters or silently truncate 128-bit values to a machine word.
struct NVMeProbe {
    let bytes: [UInt8]

    init?(_ page: [UInt8]) {
        guard page.count == 512, page.contains(where: { $0 != 0 }),
              page.contains(where: { $0 != 255 }), page[3] <= 100, page[4] <= 100 else { return nil }
        bytes = page
    }

    private func counter(_ offset: Int) -> UInt64? {
        guard bytes[(offset + 8)..<(offset + 16)].allSatisfy({ $0 == 0 }) else { return nil }
        return bytes[offset..<(offset + 8)].reversed().reduce(0) { ($0 << 8) | UInt64($1) }
    }

    func findings() -> [Finding] {
        let source = "NVMe · SMART health log 02h"
        let flags = bytes[0]
        let labels = ["low spare", "temperature", "degraded reliability", "read-only medium",
                      "volatile backup failure", "persistent memory", "reserved flag 6", "reserved flag 7"]
        let issues = labels.enumerated().compactMap { index, label in (flags & (1 << index)) == 0 ? nil : label }
        let hasAlert = !issues.isEmpty
        let spare = bytes[3], threshold = bytes[4], used = bytes[5]
        var result = [
            Finding("storage.nvmecritical", .storage, "NVMe critical warning", hasAlert ? issues.joined(separator: ", ") : "No flags reported",
                    status: hasAlert ? .failed : .passed,
                    detail: hasAlert ? "Stop disk tests. Seek professional diagnostics before buying." : "No current controller warning. Failures can occur without advance notice.",
                    source: source, confidence: .high, critical: hasAlert),
            Finding("storage.wear", .storage, "Estimated SSD endurance used", "\(used)%",
                    status: used >= 100 ? .warning : .info,
                    detail: "Controller estimate. Values can exceed 100%. This does not predict a failure date.", source: source),
            Finding("storage.spare", .storage, "Available SSD spare", "\(spare)%",
                    status: spare < threshold ? .warning : .info, detail: "Controller warning threshold \(threshold)%.", source: source,
                    critical: spare < threshold)
        ]
        let kelvin = Int(bytes[1]) + (Int(bytes[2]) << 8)
        if (250...423).contains(kelvin) {
            result.append(Finding("storage.temperature", .storage, "SSD composite temperature",
                                  "\(ProbeValue.decimal(Double(kelvin) - 273.15)) °C", source: source))
        }
        for (offset, id, label) in [(32, "read", "Lifetime host reads"), (48, "written", "Lifetime host writes")] {
            if let units = counter(offset) {
                let tb = Double(units) * 512_000 / 1_000_000_000_000
                result.append(Finding("storage.\(id)", .storage, label, "\(ProbeValue.decimal(tb, 3)) TB",
                                      detail: "NVMe data units of 512,000 bytes, rounded by the controller.", source: source))
            }
        }
        if let cycles = counter(112) {
            result.append(Finding("storage.powercycles", .storage, "SSD power cycles", "\(cycles)", source: source))
        }
        if let hours = counter(128) {
            result.append(Finding("storage.hours", .storage, "SSD power-on hours", "\(hours) h",
                                  detail: "Controller power states can exclude sleep and idle time. This cannot establish the Mac's age.", source: source))
        }
        if let unsafe = counter(144) {
            result.append(Finding("reliability.unsafe", .reliability, "SSD unsafe shutdowns", "\(unsafe)",
                                  detail: "Lifetime count of power losses without shutdown notification. It cannot establish recency or cause.", source: source))
        }
        if let errors = counter(160) {
            result.append(Finding("storage.mediaerrors", .storage, "Media and integrity errors", "\(errors)",
                                  status: errors > 0 ? .warning : .info,
                                  detail: errors > 0 ? "Unrecovered errors have been logged. Pause testing and request a professional assessment." :
                                    "A zero controller counter cannot exclude all faults.", source: source, critical: errors > 0))
        } else {
            result.append(Finding("storage.mediaerrors", .storage, "Media and integrity errors", "Counter exceeds display range",
                                  status: .inconclusive, detail: "Confirm the drive's health independently.", source: source, critical: true))
        }
        if let entries = counter(176) {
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

    static func isInternalPhysical(_ info: ProbeMap, requested: String) -> Bool {
        guard ProbeValue.token(requested, #"disk[0-9]{1,4}"#) != nil,
              info["DeviceIdentifier"] as? String == requested, ProbeValue.bool(info["Internal"]) == true,
              ProbeValue.bool(info["WholeDisk"] ?? info["Whole"]) == true,
              ProbeValue.bool(info["RemovableMedia"] ?? info["Removable"]) != true,
              ProbeValue.bool(info["Ejectable"]) != true,
              ProbeValue.text(info["VirtualOrPhysical"])?.lowercased() == "physical" else { return false }
        return true
    }

    static func canVerify(_ info: ProbeMap) -> Bool {
        ProbeValue.bool(info["Internal"]) == true && ProbeValue.text(info["MountPoint"]) == "/"
            && ProbeValue.text(info["FilesystemType"])?.lowercased() == "apfs"
    }

    static func verification(_ text: String?) -> Finding {
        let completed = text?.split(whereSeparator: \.isNewline).contains { line in
            line.trimmingCharacters(in: .whitespaces).lowercased() == "file system check exit code is 0"
        } ?? false
        return Finding("storage.filesystem", .storage, "Startup volume verification", completed ? "Exit code 0" : "Not confirmed",
                       status: completed ? .passed : .inconclusive,
                       detail: completed ? "A read-only live check completed. This does not inspect every volume or establish hardware health." :
                        "Check may have been interrupted, unsupported, localized or found an issue. Ask the seller to review Disk Utility before paying.",
                       source: "diskutil verifyVolume /", confidence: completed ? .medium : .low)
    }

    let info: ProbeMap
    var smart: NVMeProbe?
    var modelID: String?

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
        if let smart {
            result += smart.findings()
        } else {
            result.append(Finding("storage.wear", .storage, "NVMe wear and error counters", "Unavailable", status: .unsupported,
                                  detail: "The drive or macOS did not return a usable NVMe health log. Missing wear data is not a clean bill of health.",
                                  source: "IOKit · NVMe SMART", confidence: .low))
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
                if StorageProbe.isInternalPhysical(info, requested: disk) { eligible.append((disk, info)) }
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
        if !context.isCancelled(), ProbeValue.bool(info["SolidState"]) == true,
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
