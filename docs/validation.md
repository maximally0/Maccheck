# Validation record

MacCheck 1.0.1 was built and exercised on GitHub-hosted Macs. These are virtualized environments. This confirms software paths, architecture compatibility on those runners and particular outputs. It **does not** establish accuracy on any individual MacBook.

## Published files

[MacCheck v1.0.1](https://github.com/maximally0/Maccheck/releases/tag/v1.0.1) comes from [commit 4dfcca2](https://github.com/maximally0/Maccheck/tree/4dfcca2e8deffafbdcd39c12b20ab3520bd22325). The [release workflow](https://github.com/maximally0/Maccheck/actions/runs/51934408098) built both architectures, checked the disk images, tested the packaged universal app on another Intel host and published five assets. Apple Developer ID credentials were unavailable. The signatures are ad hoc.

On 26 December 2026, [a separate download test](https://github.com/maximally0/Maccheck/actions/runs/51935243489) fetched the public files without credentials. Each runner checked the SHA-256 manifest, executable architectures and deployment target, compared the fallback script with the source tag and mounted the disks read-only. The universal disk image and ZIP contained identical executable bytes. Each launch below checked that the executable remained running for five seconds.

| Released app | Intel · macOS 15 | Apple silicon · macOS 26 |
| --- | --- | --- |
| Universal ZIP expanded with ditto | Launched | Launched |
| Universal DMG, app on mounted volume | Launched | Launched |
| ARM-only DMG, app on mounted volume | Signature verified, incompatible with Intel | Launched |

An independent download from each **latest** link in the README also returned HTTP 200. All five files matched the release workflow artifacts byte for byte and the digests in GitHub’s release metadata. The published universal DMG is 3,501,520 bytes. Its SHA-256 for **v1.0.1 only** is `c2ffd56919e68faf8d5954cd39603dd9df773e68c7c659ce40293f29ff08c769`. See the [versioned checksum file](https://github.com/maximally0/Maccheck/releases/download/v1.0.1/SHA256SUMS.txt) for all four payloads.

These checks used direct process launches. A browser download followed by double-clicking in Finder can still trigger Gatekeeper. Use the [first-time guide](first-mac.md#4-open-maccheck) and keep security protections enabled.

## What changed before publication

An [independent Intel run](https://github.com/maximally0/Maccheck/actions/runs/51933749548) of the v1.0.0 candidate exposed a Metal loader assertion as a SwiftUI Canvas first drew a live graph. The normal scan and short Metal test had both passed. The v1.0.0 release was stopped before publication. Its source tag remains available for traceability.

Version 1.0.1 draws charts with AppKit. The separate Metal compute and rendering benchmarks are unchanged. The release workflow now requires an actual Quick Scan, a live graph, cancellation after at least ten CPU samples and successful reopening of the partial report with the completed samples retained and no score. The new check passed on both the [Intel release host](https://github.com/maximally0/Maccheck/actions/runs/51934408098) and [Apple silicon](https://github.com/maximally0/Maccheck/actions/runs/51934401887). The [live graph screenshot](images/live.png) comes from the Apple silicon debug run.

## What ran

| Environment | Evidence |
| --- | --- |
| [Intel, macOS 15](https://github.com/maximally0/Maccheck/actions/runs/51934401942) | v1.0.1 ran 121 XCTest cases. 120 passed, the opt-in integration test was skipped and there were no failures. A short Metal workload, seven Quick Scan probes, CLI integration and optimized Intel build succeeded. The app exported and reopened its redacted ZIP with 58 observations and rejected an attempted overwrite and symlink import. |
| [Apple silicon, macOS 26](https://github.com/maximally0/Maccheck/actions/runs/51934401887) | v1.0.1 ran 121 XCTest cases. 120 passed, the opt-in integration test was skipped and there were no failures. The UI check verified local key events, performed a live Quick Scan with 49 observations and reopened a report. Both app variants started on Apple silicon. The job mounted and verified both disk images. |
| [Tagged Standard Inspection](https://github.com/maximally0/Maccheck/actions/runs/51934408083) | The optimized v1.0.1 build completed 11 checks in 167.893 seconds on Apple silicon with macOS 26. CPU (90.5 seconds), Metal compute and rendering (60.9 seconds), memory patterns (10.6 seconds) and three temporary-file passes (1.1 seconds) verified their outputs. These timings are test evidence, never a MacBook baseline. |
| [Extended Forensic workloads](https://github.com/maximally0/Maccheck/actions/runs/51930773260) | The optimized 689828f build completed all 11 checks on Apple silicon with macOS 15 in 817.981 seconds. Output verification passed for CPU (420.5 seconds), Metal (360.9 seconds), memory (30.5 seconds) and seven temporary-file passes (1.4 seconds). The test excluded the optional battery discharge, controller reads and filesystem verification. |
| [Apple silicon, macOS 15](https://github.com/maximally0/Maccheck/actions/runs/51930773179) | The 689828f build also passed the Swift, app capture, CLI, universal packaging and disk image checks on macOS 15. |
| Linux, Swift 6.1.2 | 114 portable tests passed in debug, optimized and AddressSanitizer builds. The sanitizer run checked memory access with leak detection disabled. The suite covers parsing, redaction, scoring, safety, reference matching, workload logic, ZIP integrity and report round trips. Linux does not compile the macOS UI. |
| Battery simulation | A separate optimized Linux test ran the controlled ten-minute loop for 600.119 seconds with synthetic battery input. The test checked the recorded timeline, report reopening and ZIP generation. This validates the software path only. It supplies no endurance figure for any MacBook. |
| Catalog checks | The [model lookup](models.md) covers 72 identifiers. Testing the Swift tables against their own entries accepted 262 identifier, chip, CPU, GPU and memory combinations and 186 identifier and disk capacity pairs. Missing observations stayed inconclusive and an incorrect chip raised a warning. The 128 unique Apple Diagnostics identifiers matched [Apple's code list](https://support.apple.com/en-us/102334). |
| Offline report | A synthetic redacted ZIP had 22 files. A browser opened the HTML locally at widths of 1360, 1024, 390 and 320 pixels. The checks covered light and dark appearance, all 89 fixture observations, 57 checklist items and navigation. There were no external network requests. |
| Shell fixtures | Seven synthetic cases cover management, absent readings, an Apple Fabric SSD, an external disk, a local negative enrollment reading, a virtual host and an ADE-positive result. The standalone shell script also ran on macOS. |
| Distribution tooling | ShellCheck passed for the fallback and packaging scripts. Actionlint passed for the GitHub Actions workflows. The printable checklist has 14 form fields and its QR code decoded to the public repository URL. |

The app rejects a positive virtualization indicator for purchase purposes. Seeing **Do not pay** in a runner's report is expected. The guest may expose only a simulated display and local filesystem. It cannot provide a meaningful physical SSD identity, battery discharge history or panel inspection.

## What remains unverified

- The minimum deployment target is macOS 13. Both executable slices are checked. Actual launches on macOS 13 and 14, and on every later OS update, still need compatibility testing.
- No physical MacBook was available for this release validation. Real battery wear, health, replacement history, charging, optional AppleSMC readings, fans, CPU and GPU temperatures, SSD wear, physical memory faults and real-world performance require hardware. A VM passing a Metal test says nothing about the panel or discrete GPU in a particular laptop.
- Camera and microphone permission prompts, built-in audio quality, Touch ID, the display, every key and port, Bluetooth, Wi-Fi, sleep and lid behaviour must be tested on a physical device.
- No simulated parser result is a live activation, MDM, recovery or corporate-release test. The buyer still has to witness the seller’s transfer and online setup. No real seller data, erasure or account change was needed in testing.
- The initial build uses local ad hoc signatures. Apple Developer ID signing, Apple notarization and a clean web-download launch with quarantine on a physical retail Mac remain separate release checks.
- The performance reference database has no eligible cohorts. Results of virtual machines and developer computers are excluded from expected performance figures.

## Field validation checklist

Use dedicated test devices with explicit authorization. Record only the model identifier, OS and app version, the expected signal, actual status and steps to reproduce. Remove identifiers and never publish private reports.

1. On a stock Ventura Intel notebook and on Apple silicon with current macOS, verify the checksums, open the download through Finder, test the keyboard-only workflow and repeat in dark appearance. Leave security features enabled.
2. Include a fanless Air, an actively cooled Pro and a machine with older Intel graphics. Compare System Information, Battery Health, Disk Utility and the order receipt with recorded readings. Check for missing or mismatched values. Confirm absent sensors remain labelled.
3. Try denying microphone and camera access, then authorize them individually on a designated test account. Confirm previews stop on navigation and timeout. Test the keyboard layout, speakers and each applicable connector using known-good accessories.
4. Run a Standard scan with a suitable adapter. Cancel at each stage on separate runs, checking that the report remains partial. Verify a controlled discharge only on a safe, healthy battery. Do not intentionally overheat, drain or damage equipment.
5. Reopen a redacted ZIP's `report.json` after a restart. Enter Apple Diagnostics codes, inspect untested checks and verify a new ZIP without overwriting the original. Confirm serial numbers, network details, paths and unselected notes are absent from every member.
6. For ownership coverage, use a lab device with a known configuration and a consenting owner. Record whether reported states match the administrator’s records. Never bypass a restriction or reset a production device to test this software.

See also [the compatibility matrix](probes.md#model-coverage), [benchmark procedures](benchmarks.md#reproducing-the-tests), [release checks](releases.md) and [contribution guidance](../CONTRIBUTING.md).
