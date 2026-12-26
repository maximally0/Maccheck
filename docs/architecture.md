# How MacCheck works

MacCheck is one Swift Package with a macOS 13 SwiftUI executable, a testable core, a small C bridge and a vendored ZIP library. The stand-alone shell script is independent. There is no server, helper installation, login item, database service or updater.

```text
MacCheck.app
    SwiftUI and AppKit views
        InspectionStore  ───►  one in-memory Inspection
            │                         ▲
            ▼                         │
        ScanPlan  ───►  ProbeEngine  ──┤
                  └─►  BenchmarkEngine ┘
            │
            ▼
       measurements + buyer responses + seller comparisons
            │
            ▼
       Assessment  ───►  Report  ───►  redacted ZIP
```

## Native application

[MacCheckApp](../Sources/MacCheck/MacCheckApp.swift) owns one inspection window. [InspectionStore](../Sources/MacCheck/InspectionStore.swift) serializes user-visible changes on the main actor. A dispatch queue runs one diagnostic at a time so two workloads cannot contend. A cancellation token is checked between bounded units of work. Request identities reject callbacks from older scans. A temporary sleep-prevention activity ends when the scan ends. Starting a new inspection clears the prior session.

The screen, key, trackpad and audiovisual tools live under [Sources/MacCheck](../Sources/MacCheck). They use AppKit event delivery in the test view, Core Graphics, AVFoundation and native controls. No global key event monitor is installed. Camera and microphone permissions are requested only for the corresponding user action. A test view cannot mark its own physical inspection row as passed.

## Core data flow

- [Models](../Sources/MacCheckCore/Models.swift) defines a `Finding` with a stable ID, area, status, value, rationale, source, confidence, sensitivity, severity and optional numeric samples. [ScanPlan](../Sources/MacCheckCore/ScanPlan.swift) orders checks and supplies time weights, prerequisites, the write budget and stop rules.
- The [probe dispatcher](../Sources/MacCheckCore/ProbeEngine.swift) receives a cancellation-aware context. Platform-specific adapters use system frameworks or Foundation Process with fixed commands. Parsers apply units, bounds and allowlists. [ProbeSMART](../Sources/ProbeSMART) reads a defined prefix of an available NVMe interface. [Optional sensor reads](../Sources/MacCheckCore/ProbeSensors.swift) require a known model and a supported channel map.
- The [benchmark engine](../Sources/MacCheckCore/BenchEngine.swift) has separate CPU, Metal, memory, file and battery workloads. A shared monitor observes thermal, battery, memory and power conditions. [Reference matching](../Sources/MacCheckCore/BenchReference.swift) takes place entirely offline. See [timing and safety](benchmarks.md).
- [SellerInfo](../Sources/MacCheckCore/Seller.swift) validates structured claims before comparison. [ManualCatalog](../Sources/MacCheckCore/PhysicalCatalog.swift) defines the hands-on checklist and required transfer observations. [Apple Diagnostics](../Sources/MacCheckCore/PhysicalDiagnostics.swift) maps buyer-entered codes to documented meanings.
- [Assessment](../Sources/MacCheckCore/Assessment.swift) derives findings and purchase guidance from current data. A manual pass is marked separately from an automatic verification. Critical results suppress a score regardless of throughput. See [decision rules](methodology.md).

## Export and reopening

[Report](../Sources/MacCheckCore/Report.swift) snapshots the inspection at the moment a destination is chosen. Redaction and structured field validation happen **before** serializing the individual files. HTML escapes text, disallows scripts, network and objects using a content security policy, and contains its own styles and charts. Markdown escapes markup. The [AI instructions](../Sources/MacCheckCore/ReportText.swift) are a fixed project resource independent of seller input.

The ZIP is built in memory with [ZIPFoundation](../Vendor/ZIPFoundation). All member names are constants. The destination is opened exclusively as a new file. The export never intentionally replaces an existing file. A partial report describes unfinished checks and a running inspection can continue after the snapshot.

Reopening accepts a user-selected regular `report.json` of the same app and schema version, up to 8 MiB. It validates field lengths, numeric samples, ID uniqueness and check membership. The app does not extract user ZIPs or execute files. It reconstructs known checklist rows and recomputes assessments. A previously running scan becomes cancelled. Imported readings are low-confidence and the app displays a persistent warning. A reopened session cannot append automatic results from another computer. There is no tamper-proof attestation.

## Distribution and tests

[Package.swift](../Package.swift) excludes the UI on Linux to allow broad fixture coverage. GitHub Actions builds natively on Apple silicon and Intel, exercises platform-specific probes and runs the bounded workloads. A debug-only capture path renders the same SwiftUI window during CI. It is absent from optimized builds. [Packaging](releases.md) creates an arm64 app and a dual-architecture app from independently built executables, plus the shell fallback and a checksum manifest.

The shell fallback relies on macOS Bash, Apple system utilities, awk and ZIP tools. It makes a separate five-file report with basic readings. There is no code path from shell data back into the native app.
