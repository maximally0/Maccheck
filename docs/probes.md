# How MacCheck reads a Mac

[Buying checklist](manual.md) · [Workload methods](benchmarks.md) · [Source for the probes](../Sources/MacCheckCore/ProbeEngine.swift)

MacCheck records **local evidence at a particular time**. A seller can reset the system, swap a board or clear logs. Several Apple tools read from the same firmware. When those readings agree, a buyer still needs to verify the case, receipt, account removal and online activation.

Start with the ownership checks. A good benchmark cannot compensate for Activation Lock or management by an organization.

## What each result means

| Observation | How MacCheck collects it | What to check in person |
| --- | --- | --- |
| Chassis generation | Kernel model identifier and local Apple model tables | Compare the case size, ports, invoice and box. Some Intel years share an identifier. |
| Chip, core types and memory | Kernel CPU information, named performance levels, System Information and ProcessInfo | Compare the full chip name including Pro or Max, core counts and installed RAM with the listing. |
| Graphics and display | System Information, Metal default device and Core Graphics display mode | A scaled screen mode can have different dimensions from the panel. Run the solid-colour tests and inspect each screen. |
| Battery and adapter | IOKit power sources, AppleSmartBattery and System Information | Check Battery Health, the adapter label, cable, swelling and operation both plugged in and unplugged. |
| Internal drive | A single physical internal disk selected with diskutil, plus NVMe health information when available | Confirm the internal drive is large enough. Check Disk Utility if selection is ambiguous. |
| Thermal behaviour | macOS thermal pressure, power-management limits and exposed sensor channels | Inspect sustained performance in the context of cooling, power supply, room temperature and other running tasks. |
| Reliability | System diagnostic report metadata and selected kernel shutdown messages | Ask about unexplained restarts, failed wakes and service records. A clean installation may have no history. |
| Wi-Fi, Bluetooth and ports | Passive radio, route and bus metadata | Confirm actual transfers and pairing with the seller. A detected controller does not verify the connector. |
| Management and locks | Local enrollment status, visible profile counts, Activation Lock and boot-security indicators | Obtain proof of release. Witness a reset and online setup before paying. |

A **warning** names a reason to investigate. An **inconclusive** result means the available evidence did not settle the question. **Unsupported** means this probe could not obtain that field here. Values that come solely from the buyer are marked separately. Neither unsupported nor inconclusive results count as successful tests.

## Model coverage

Use the [model lookup](models.md) for individual identifiers, processor options, screen specifications, disk tiers and Intel compatibility.

The app targets macOS 13 and later. The individual Mac also needs an operating system compatible with its own hardware. The catalog identifies the following notebook families. These are identification rules, **not a claim of physical validation** on every model.

| Notebook | Identifiers or generations | Cooling |
| --- | --- | --- |
| Apple silicon MacBook Air | M1 through M5 families, including both sizes where offered | Fanless |
| Apple silicon MacBook Pro | M1 through M6 families, including the 2026 PROLED XDR models | Active |
| MacBook Neo | Mac17,5 with the A18 Pro generation | Fanless |
| Intel MacBook Air and Pro | Catalog entries from 2013 through 2020. Normal Ventura support starts later and varies by model. | Active |
| Intel 12-inch MacBook | 2015, 2016 and 2017 catalog entries. The 2017 model supports Ventura. | Fanless |
| Unrecognized or virtual hardware | Report observed identifiers, chip and system data where exposed | No inferred cooling design |

A virtual model identifier or a positive kernel hypervisor guest signal blocks purchase guidance and reference matching. Virtual devices can report real measurements of the guest, but they cannot establish the physical host’s identity or ownership. Absence of these signals does not prove the system is unmodified.

The rules use Apple's [MacBook Air](https://support.apple.com/en-us/102869), [MacBook Pro](https://support.apple.com/en-us/108052) and [MacBook](https://support.apple.com/en-us/103257) model tables. See also [MacBook Neo specifications](https://support.apple.com/en-us/126322), [M5 Pro and M5 Max configurations](https://support.apple.com/en-us/126318), [M6 specifications](https://support.apple.com/en-us/148300) and [Apple's model and serial number instructions](https://support.apple.com/en-us/102767). The Neo identifier is cross-referenced against the [Stats model catalog](https://github.com/exelban/stats/blob/master/Kit/plugins/SystemKit.swift).

For the Apple silicon notebooks in this catalog, the [offline option tables](../Sources/MacCheckCore/ProbeFactory.swift) compare the chip, CPU and GPU core counts and installed RAM **together** against combinations from 28 Apple Tech Specs sheets, including the [14-inch M5](https://support.apple.com/en-us/125405). Each row stores its source article number and each comparison includes the source URL. A missing field leaves an otherwise plausible configuration inconclusive. An unexpected combination is a reason to check the original order, especially for regional or special configurations.

Storage is checked separately across the published capacities for the whole chassis, with a 10% allowance for provisioning and unit differences. The catalog panel specification is reference information. Scaled display modes and the factory specification are kept separate. No result from the tables substitutes for a missing measurement, a part authenticity check or a performance benchmark.

MacCheck reads physical and logical core counts separately. It prefers the maximum CPU configuration exposed for this boot and records any lower currently available physical CPU count separately. System Information can supply a second total when its cluster counts add up. MacCheck labels performance, efficiency and super cores only when the kernel names them. A core count is never filled in from an advertised configuration. Intel models may lack comparable GPU core counts. System Information can also expose memory type, vendor, rated speed and DIMM fault status. Module error counters are frequently unavailable, particularly with unified memory.

System RAM uses the Mac convention of 1,073,741,824 bytes per GB. Internal disk capacity uses decimal GB. An APFS volume or a snapshot of one is never added to the physical disk capacity.

A model number in System Information is generally a sales part number, distinct from the A-number printed on the enclosure. A known order code can resolve an Intel identifier shared across years. Unrecognized and custom orders retain the wider year range. For catalogued Intel Air and Pro models, the report includes the latest compatible macOS listed by Apple in December 2026. A newer installed system warrants checking the installation history. Confirm current app and security update support separately.

MacCheck compares the serial from System Information with the I/O Registry and checks the seller's serial when supplied. Repeated-character and obvious placeholder serials require review. A disagreement can follow board repair. Ask for documentation. Matching readings alone cannot authenticate the computer. Randomized Apple serial numbers are never used to infer a manufacture date.

## Battery readings

- Cycle count is a cumulative count of equivalent full discharge cycles. For models in this catalog Apple lists a 1,000-cycle limit. This is a service planning threshold. Compare [Apple's limits](https://support.apple.com/en-us/102888) and [battery service guidance](https://support.apple.com/en-us/108376).
- MacCheck prefers the maximum capacity percentage reported by macOS. It separately calculates full-charge capacity divided by design capacity when comparable readings exist. A raw ratio may exceed 100% or differ from Apple's estimate. Extremely implausible ratios are marked inconclusive. A 15-point discrepancy is a MacCheck recheck prompt, without any assertion of component replacement.
- Apple's normalized current charge and maximum charge fields may be percentages. MacCheck avoids treating those as mAh. IOPS capacity units can differ from registry units, so the app uses IOPS capacity fields only within same-source ratios.
- Signed battery power is current in mA times voltage in mV divided by one million. Positive means charging, negative means discharging. MacCheck prefers instantaneous current and shows the controller's average separately if it differs. A connected adapter may also power the computer directly. Adapter wattage, selected supply profile and actual battery flow describe different things.
- A low charge rate can reflect battery management, heat, a battery near full charge, cable limits or inadequate adapter power. Conflicting readings merit another measurement once power has stabilized.
- AppleSmartBattery temperature readings use hundredths of a degree Celsius where exposed. The public power-source temperature key has separate whole-degree units. 45 °C is a conservative MacCheck workload cutoff. It does not diagnose a failed component.
- A supported SMBus manufacture date is shown only for a plausible calendar date. A battery made after the purchase date warrants checking the repair paperwork. Pack firmware, hardware and cell revisions may also be present. Pack and adapter serials are sensitive. Reported branding and charge cycles alone cannot establish authenticity.
- An explicit internal battery failure or nonempty list of failure modes stops stress testing. Only known IOKit fault labels are shown. Other causes are reported generically.
- Cell readings are accepted only in plausible ranges and when their sum broadly agrees with the pack voltage. The spread has no automated health threshold.
- An endurance estimate requires the separate [controlled discharge test](benchmarks.md). A single current reading is insufficient.

The implementation uses [Apple's IOPowerSources interface](https://github.com/apple-oss-distributions/IOKitUser/blob/main/ps.subproj/IOPowerSources.h) and [power-source key definitions](https://github.com/apple-oss-distributions/IOKitUser/blob/main/ps.subproj/IOPSKeys.h). Some manufacturer fields in the I/O Registry are model-dependent and can disappear after an OS update.

## Drive safety and health

The app asks diskutil for internal physical disks only. It verifies the whole disk and internal location again before reading health information. Some Apple Fabric SSDs return `Unknown` for their physical status even in this filtered list. MacCheck accepts that specific case only with matching disk and parent identifiers, a GUID partition map, solid-state storage, a non-removable drive and no ejection capability. Virtual disks, external drives and ambiguous multi-disk configurations are excluded. No disk number is assumed.

The SMART summary is independent of detailed wear and error counters. MacCheck first looks for known NVMe fields in `diskutil info -plist` under `SMARTDeviceSpecificKeysMayVaryNotGuaranteed`. The presence of one metric does not imply that missing flags or error counts are zero. In particular, a verified SMART summary and a nonzero media error count can coexist.

If usable counters are absent, the app can query an IOKit plug-in when the selected SSD advertises NVMe SMART capability and provides the matching interface. The read-only adapter uses the ABI prefix documented by [Stats](https://github.com/exelban/stats/tree/master/Modules/Disk), credited in the [third-party notices](../THIRD-PARTY-NOTICES.md). This optional interface is not a public SDK guarantee. A missing interface, rejected read or invalid page leaves wear data unavailable. No SMART feature is enabled or altered.

The 512-byte NVMe SMART / Health Information page, log identifier 02h, contains controller estimates, lifetime counters and current warning flags. MacCheck decodes little-endian fields and omits counts too large for its supported numeric range. The [NVMe specifications](https://nvmexpress.org/specifications/) define the counters. Host transfer totals use 512,000 bytes per data unit. Percentage used can exceed 100%. Unsafe shutdowns have no timestamps and controller error-log entries can include unsupported commands. A failed SMART status, critical warning, depleted spare reserve or unrecovered media errors warrants pausing further workloads.

Optional live verification runs only for a confirmed mounted internal APFS startup volume. The command is `diskutil verifyVolume /`. It can temporarily slow or pause the Mac. Save work first. Only an explicit successful filesystem check and successful utility exit count as a pass. MacCheck never invokes a repair, format, partition or erase operation. The [separate disk benchmark](benchmarks.md) uses a small temporary file.

## Thermals and reliability

MacCheck reads [ProcessInfo thermal state](https://developer.apple.com/documentation/foundation/processinfo/thermalstate), any power limits exposed by `pmset -g therm` and available legacy I/O Registry hardware sensor channels. It also samples the battery and reads the SSD composite temperature when those fields are available. Individual CPU and GPU temperatures and fan RPM are usually absent from the legacy interface on recent MacBooks. MacCheck does not control fans, request elevated powermetrics access or infer an exact temperature from thermal pressure. A fanless Air or Neo can slow under sustained load by design.

### Optional controller readings

**Extra fan & temperature readings** is off by default in every mode. Select it only with the seller's permission. Apple provides the [IOKit transport](https://github.com/apple-oss-distributions/IOKitUser/blob/main/IOKitLib.h) but does not document this controller protocol or guarantee what each sensor measures. Treat these estimates as low-confidence context. Missing readings are common and do not justify a diagnosis.

The [reader](../Sources/MacCheckCore/ProbeSensors.swift) checks that the kernel processor and MacBook identifier agree on a supported family. It skips recognized virtual machines. It requests metadata and values for two fixed CPU and two fixed GPU channels, reporting the highest usable reading from each pair. A channel can reflect a nearby sensor or one part of a chip. This is a sample of the available channels and can miss hotter areas. On actively cooled notebooks it also requests a fan count and up to two current fan speeds. A fan can stop at idle.

The reader uses only an ordinary user connection to AppleSMC. It validates the 80-byte reply, result, status, data type, size and value range. It contains no key enumeration or write, fan control, privileged helper, private framework or command interpreter. A failed request never triggers an elevation prompt. The connection closes after each sample.

When the optional initial read succeeds, the selected [workloads](benchmarks.md) may repeat the sample at most once every five seconds. A mapped temperature reaching 105 °C stops further workload testing as a precaution. It does not establish a defective part. The macOS thermal-pressure and battery safeguards apply independently.

### Crash and shutdown history

Only the system diagnostic report directory and its Retired subdirectory are considered. Names and modification dates classify kernel panics, GPU restarts, sleep or wake failures and shutdown stalls from the last 30 days. Forensic Inspection extends that window to 90 days. Where reports are found, the app identifies how many were modified in the past seven days. It skips symlinks, limits the directory walk and never opens a crash report. Several files can represent one incident. Missing access, retention limits and clock changes affect coverage.

A separate seven-day unified log query restricts results to kernel messages beginning with the previous-shutdown-cause label. Only matching integer codes are retained. There is no universal documented mapping from these codes to hardware faults. The app retains no raw log text, process paths or report filenames.

## Ownership and startup security

- `profiles status -type enrollment` reports local MDM and automated enrollment indicators. Positive status is a purchase blocker. If a management server is listed without a clear enrollment status, the app also holds the purchasing recommendation pending review. The server address is discarded. A local negative status cannot rule out future assignment, a deferral or enrollment after reset. MacCheck never requests a fresh enrollment profile or contacts an enrollment service.
- `profiles list -type configuration` reports visible profiles. A standard account may have limited visibility. Only counts are used. Ask the seller to review management payloads, unfamiliar certificates, VPNs, proxies and restrictions in System Settings. No profiles are removed.
- System Information supplies Activation Lock status on supported devices. An enabled lock blocks purchase. Find My state, Apple Account removal, Recovery Lock and the seller's authority to sell require guided verification.
- System Information may report a boot security policy. `csrutil status`, `csrutil authenticated-root status`, `spctl --status` and `fdesetup status` read separate protection states. None changes a setting. A non-default boot policy can have a legitimate explanation. Ask the seller to demonstrate Recovery.
- On eligible Apple silicon Macs with macOS 26 or later, the seller can show **System Settings → General → About → Parts & Service** if it appears. Absence of that section cannot prove an original display, battery or board. Apple Support article 123123 explains the Genuine, Used, Unknown and Unverified labels. Article 123128 explains how Repair Assistant can finish calibration. MacCheck never starts calibration. Resolve any unfinished repairs or parts locks with the seller.
- Move the report off the computer before the seller resets it. Witness activation online and continue through Setup Assistant to the desktop. A previous owner's credentials, Remote Management, required organizational sign-in or deferred enrollment all require resolution before payment. For institutional equipment, obtain proof that the organization released this device.

See Apple's [Activation Lock guidance](https://support.apple.com/en-us/102541), [Automated Device Enrollment](https://support.apple.com/guide/deployment/automated-device-enrollment-management-dep73069dd57/web), [Apple silicon boot process](https://support.apple.com/guide/security/secure-boot-secac71d5623/web), [T2 Startup Security Utility](https://support.apple.com/en-us/102522), [Parts & Service history](https://support.apple.com/en-us/123123), [Repair Assistant](https://support.apple.com/en-us/123128) and [seller transfer checklist](https://support.apple.com/en-us/102773).

## Privacy and supported APIs

The app uses [Core WLAN interface mode](https://developer.apple.com/documentation/corewlan/cwinterface/interfacemode()), [signal strength](https://developer.apple.com/documentation/corewlan/cwinterface/rssivalue()) and [transmit rate](https://developer.apple.com/documentation/corewlan/cwinterface/transmitrate()) plus SystemConfiguration's local route state. A client association indicates a link with an access point. A Wi-Fi link rate describes radio negotiation. Internet speeds also depend on the local network and service provider.

USB inventory uses the host controller report on macOS 26 and later, with the earlier USB report as a fallback. Bluetooth and USB inventory can contain names and addresses in the operating system's transient response. MacCheck retains only whitelisted states and counts. It does not discover nearby devices, scan networks, connect to a network, pair accessories or upload results.

Subprocesses use fixed system executable paths, explicit argument arrays, no shell, disabled input and bounded output. Utility output is parsed in memory. Timeouts, permission failures, unrecognized localization, incomplete data and unsupported fields must never produce a clean result by default. Apple System Information and registry keys vary by macOS release.

## Open-source review and verification

- [Stats](https://github.com/exelban/stats) supplied MIT-licensed NVMe ABI details, examples of battery property semantics and the optional [SMC read protocol](https://github.com/exelban/stats/blob/623dbb9e71541cd00d06fa603776bc0616016a67/SMC/smc.swift) and [sensor assignments](https://github.com/exelban/stats/blob/623dbb9e71541cd00d06fa603776bc0616016a67/Modules/Sensors/values.swift). MacCheck uses small read-only adapters and its own parsers. The full monitoring app is not bundled.
- [SMCKit](https://github.com/beltex/SMCKit/blob/master/SMCKit/SMC.swift) served as an independent check on the SMC packet size and read operations. Its driver wrapper and command-line tool are not included.
- [smartmontools](https://github.com/smartmontools/smartmontools) demonstrates broad SMART coverage. MacCheck does not include its GPL implementation, SMART control operations or a smartctl runtime dependency.
- [macmon](https://github.com/vladkens/macmon) demonstrates additional Apple silicon telemetry through private APIs. Those interfaces are omitted here to limit compatibility and permission risks.

Run `swift test --filter Probe` to exercise synthetic parser fixtures, malformed input, privacy filtering, management overrides, SSD byte order, sensor scaling, power signs and cancellation. On macOS the suite also tests subprocess output limits and a live host identity read. GitHub Actions exercises all Quick Scan probes on the runner. To opt in locally after obtaining the owner’s permission, run `MACCHECK_LOCAL_SMOKE=1 swift test --filter ProbeHostSmokeTests`. Virtual machines can exercise command paths but cannot validate batteries, real sensors, connectors or SSD health. Hardware validation should be repeated on both Intel and Apple silicon with the owner's permission.
