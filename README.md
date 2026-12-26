<div align="center">
  <img src="Resources/AppIcon.png" width="100" height="100" alt="">
  <h1>MacCheck</h1>
  <p><strong>Know what you’re buying before you pay for a used MacBook.</strong></p>
  <p>Check the listing, stress-test the hardware, verify the handover and take the evidence home.</p>
  <a href="https://github.com/maximally0/Maccheck/releases/latest/download/MacCheck-universal.dmg"><img src="docs/images/download.svg" width="310" alt="Download MacCheck for Apple silicon and Intel"></a>
  <p><a href="docs/first-mac.md"><strong>First time using a Mac? Start here</strong></a>　·　<a href="docs/models.md">Look up a model</a>　·　<a href="https://github.com/maximally0/Maccheck/releases/latest">Latest release</a>　·　<a href="https://github.com/maximally0/Maccheck/releases/latest/download/SHA256SUMS.txt">Checksums</a></p>
  <p>macOS 13 Ventura or later　·　Native SwiftUI　·　Offline　·　MIT</p>
</div>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/scan-dark.png">
  <img src="docs/images/scan.png" width="100%" alt="The MacCheck app with Quick Scan, Standard Inspection and Forensic Inspection, test selection and Start scan">
</picture>

## At the shop

**[Save the one-page shop checklist](docs/shop-card.pdf?raw=true)** to your phone or print it. It includes fillable price fields, a handover checklist and a QR code back to this repository.

1. **Ask the seller first.** Have them save their work. Stop for swelling, moisture, a burnt smell or excessive heat. Bring a blank USB drive for your report.
2. **[Download the universal DMG](https://github.com/maximally0/Maccheck/releases/latest/download/MacCheck-universal.dmg)** and [verify the checksum](docs/first-mac.md#3-download-and-verify). Click the blue smiling face in the Dock to open **Finder → Downloads**. Double-click the DMG, then **MacCheck** inside it. You can run it from the disk image.
3. **Choose Quick Scan → Start scan**. Check for management, Activation Lock, storage or battery problems. Enter **Seller details** to see where the actual configuration differs from the ad. Choose Standard if the seller has more time.
4. **Open Hands-on tests and Ownership**. Try the keys, display, trackpad, camera, audio and ports. Record only what you witnessed. Use the [in-store checklist](docs/manual.md) for the tests that need accessories or a restart.
5. **Choose Review & export → Export ZIP**. Leave identifiers and notes off. Save to your own drive **before a reset**. On your own device, open `report.html`. To get a valuation, review and share `report.json` and `ai-analysis-prompt.md` with a web-enabled AI you trust.
6. **Witness the transfer before paying.** The seller handles their account, backups and reset. Watch Setup Assistant on an unrestricted internet connection all the way to the desktop. [Finish the ownership checks](docs/manual.md#witness-the-transfer-before-paying) and get a written receipt and return terms.

> [!IMPORTANT]
> **Do not pay while ownership is unresolved.** Stop for a previous owner’s account, Activation Lock, Remote Management, required organization sign-in, deferred enrollment or an unexplained recovery lock. An employer or school must release its device. No software scan can prove title or rule out later enrollment.

> [!NOTE]
> **Signing and launch.** The first release uses local ad hoc signatures, without Apple Developer ID or notarization. Gatekeeper may block it. After verifying the download, and only with the seller’s permission, follow [Apple’s app-specific Open Anyway instructions](https://support.apple.com/en-us/102445) in **System Settings → Privacy & Security**. Stop if macOS reports damage, malware or a policy restriction. Keep Gatekeeper and SIP enabled.

## Choose a download

| File | Choose this when… |
| --- | --- |
| [MacCheck-universal.dmg](https://github.com/maximally0/Maccheck/releases/latest/download/MacCheck-universal.dmg) | **Recommended.** You need one download for either Apple silicon or Intel. |
| [MacCheck-arm64.dmg](https://github.com/maximally0/Maccheck/releases/latest/download/MacCheck-arm64.dmg) | ** → About This Mac** shows an Apple chip and you prefer the smaller download. |
| [MacCheck.app.zip](https://github.com/maximally0/Maccheck/releases/latest/download/MacCheck.app.zip) | You want the standalone universal app. Double-click to expand it in Finder. |
| [maccheck-cli.sh](https://github.com/maximally0/Maccheck/releases/latest/download/maccheck-cli.sh) | You want a basic read-only shell report. [See the Terminal guide](docs/first-mac.md#basic-terminal-fallback). |
| [SHA256SUMS.txt](https://github.com/maximally0/Maccheck/releases/latest/download/SHA256SUMS.txt) | You want to check that the files match the published release. |

No Homebrew, Xcode, Python, Node.js, account or AI key is required on the inspected Mac. The automatic scans work offline. Apple coverage, online setup and current price research need internet access. GitHub’s two automatic source archives are for developers.

## How much time do you have?

| Mode | Allow | What happens |
| --- | ---: | --- |
| **Quick Scan** | 2–5 min | Identify the Mac, compare claims, and inspect battery, power, storage, security, thermal state, crash indicators and connectivity. No default stress tests. |
| **Standard Inspection** | 10–20 min | Add one-thread and multicore CPU work, Metal compute and rendering, RAM verification and timed file transfers. Work through the physical checks with the seller. |
| **Forensic Inspection** | 30–45 min | Extend the workloads and review a longer fault history. An optional ten-minute unplugged test estimates a range only when the measurements support it. |

These are planning estimates including hands-on time. The automatic portion can finish much sooner. Apple Diagnostics, the seller’s backup and online setup can take longer. **Customize tests** changes the selection. Cancel with **⌘ .** and keep a partial report. The app pauses for permission before the unplugged test.

<details>
<summary><strong>See a running CPU test and where to stop it</strong></summary>

The chart shows real measurements from a debug build on a virtual Mac. The values are unsuitable for judging a MacBook. **Finished** means the app has completed that check. Open **Test results** to see whether the requested evidence was available.

<img src="docs/images/live.png" width="100%" alt="A CPU test in progress, its live chart, Export partial ZIP on the left and Cancel scan at the bottom right">

Use **Cancel scan** to end the workload. You can save the completed readings with **Review &amp; export**. A cancelled inspection has no overall score.

</details>

## What you can verify

| Buyer’s question | Evidence in MacCheck |
| --- | --- |
| Is this really the advertised model? | Kernel model ID, sales part number, serial cross-check, chip, CPU groups, GPU, memory, physical storage, display, OS and firmware. Apple silicon configurations are compared against published Apple specifications. |
| Is the battery likely to cost me money? | Capacity, cycles, condition, actual charge flow, pack temperature, adapter data and available manufacturing details. A replacement indicator calls for a receipt. |
| Will it stay stable under load? | Verified CPU and Metal work, throughput over time, memory patterns, bandwidth, thermal pressure, available sensors, power policy and selected system fault history. |
| Can I trust the SSD? | SMART and NVMe indicators where exposed, temporary-file sequential and random I/O, latency and readback. Read-only volume verification is optional. |
| Is anything damaged or missing? | **45 hands-on checks** with full-screen colours, a moving pattern, keyboard maps, a trackpad trail, stereo sweeps, mic level, camera preview and connector tests. |
| Will I be able to use it after a reset? | Local management and lock indicators, plus **12 ownership and handover checks**. Eleven transfer steps are required before scoring. |
| What should I offer? | Condition by area, unresolved issues and concrete negotiation points. The included AI prompt requests equivalent local sales, repair quotes, fair value, opening offer, target and maximum price with dated sources. |

<p align="center">
  <a href="docs/images/keyboard.png"><img src="docs/images/keyboard.png" width="49%" alt="Keyboard map with ANSI, ISO and JIS layout selection"></a>
  <a href="docs/images/ownership.png"><img src="docs/images/ownership.png" width="49%" alt="Dark appearance showing the proof of purchase and handover checks"></a>
</p>

<details>
<summary><strong>Apple Diagnostics, restarts and reopening your inspection</strong></summary>

Apple Diagnostics runs outside normal macOS. Select **Apple Diagnostics** for Apple silicon or Intel startup instructions. The app recognizes 128 documented reference codes offline. See [Apple’s current list](https://support.apple.com/en-us/102334) for changes.

Save the ZIP before restarting. Double-click your own ZIP in Finder to expand it. Reopen MacCheck and press **⌘ O** to select `maccheck-report/report.json` from the same version. Enter the codes and finish your manual checks. Save a fresh ZIP. A reopened report is an unverified record of the earlier session. Press **⌘ N** to inspect a different Mac.

<img src="docs/images/diagnostics.png" width="100%" alt="The Apple Diagnostics guide with Apple silicon startup steps and a field for reference codes">

</details>

The images above are actual app views rendered on a macOS GitHub Actions runner. [Validation notes](docs/validation.md) distinguish software checks from physical-device validation.

## Take the evidence home

The native export is one ZIP with a `maccheck-report` folder. The self-contained HTML report opens offline, including in a browser on another computer. Start with **Before paying**. Each measurement has a source, status, explanation where applicable and a confidence level.

<details>
<summary>See every file in the native export</summary>

```text
maccheck-report/
├── report.html                   Offline report with charts
├── report.json                   Complete structured record and reopen file
├── report.md                     Readable text for analysis
├── summary.txt                   Key warnings and outstanding steps
├── hardware.json
├── battery.json
├── cpu.json
├── gpu.json
├── memory.json
├── storage.json
├── thermal.json
├── security.json
├── reliability.json
├── display.json
├── peripherals.json
├── physical.json
├── physical-inspection.json      Checklist states and any opted-in notes
├── seller-information.json
├── raw-diagnostics/
│   ├── observations.json         Selected observations only
│   └── README.txt
├── benchmark-results.json
└── ai-analysis-prompt.md
```

</details>

**Private by default.** Serial numbers and free-form notes are withheld from the normal export. Structured claims, price, city and country are included if supplied. The default market is India and INR. Change it in **Seller details**. MacCheck never uploads the report. A private export can contain serial numbers and is not encrypted. [Read the privacy policy](PRIVACY.md).

**For AI analysis**, attach the reviewed redacted JSON and paste the supplied prompt into a web-enabled assistant. It asks for a sourced **BUY**, **NEGOTIATE**, **AVOID** or **INSUFFICIENT EVIDENCE** recommendation. Check the cited listings yourself. Missing ownership evidence takes priority over any offer.

## Limits worth knowing

- The [hardware catalog](docs/probes.md#model-coverage) covers Apple silicon MacBook Air and Pro families from M1 through the latest entries listed there, MacBook Neo and supported Intel models. A Mac still needs a compatible installation of macOS 13 or later. New or unusual configurations can have missing fields.
- A process can verify only the RAM it allocates. MacCheck limits test pages to 64 MiB in Standard and 128 MiB in Forensic. Disk tests use one unlinked 64 MiB file with 204 or 476 MiB of application writes respectively. No partitions are changed.
- Temperatures, fan speeds, SMART details, replacement history and GPU utilization depend on what the Mac exposes. Extra AppleSMC reads are optional, undocumented and low-confidence. A fanless Air may slow normally.
- The versioned benchmark database starts with **no qualified comparison groups**. You see actual readings and within-run consistency. Equivalent performance comparisons stay unavailable until trustworthy matching data exists.
- A partial inspection or critical concern suppresses the overall score. A clean result cannot rule out erased logs, intermittent faults, hidden damage or later corporate enrollment. [Read how scoring works](docs/methodology.md).

## Documentation and development

[First Mac guide](docs/first-mac.md) · [In-store checklist](docs/manual.md) · [Hardware and APIs](docs/probes.md) · [Benchmarks](docs/benchmarks.md) · [Scoring](docs/methodology.md) · [Test evidence](docs/validation.md)

[Architecture](docs/architecture.md) · [Build and release](docs/releases.md) · [Open-source survey](docs/open-source.md) · [Contribute](CONTRIBUTING.md) · [Security](SECURITY.md) · [GitHub Actions](https://github.com/maximally0/Maccheck/actions)

MacCheck is independent of Apple. Original work is available under the [MIT license](LICENSE). Thanks to [ZIPFoundation](https://github.com/weichsel/ZIPFoundation) and [Stats](https://github.com/exelban/stats) for the code and interfaces used here. See [third-party notices](THIRD-PARTY-NOTICES.md).
