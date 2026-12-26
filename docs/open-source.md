# Open-source review

A used-device inspection needs a narrow, explainable set of measurements. We reviewed Mac monitoring projects, boot-time diagnostics, disk readers and buying guides. The release bundles one complete Swift library and adapts selected interfaces from Stats. Everything required to run on the inspected Mac is inside the application or part of macOS.

## What ships

| Source | How MacCheck uses it | Evidence and terms |
| --- | --- | --- |
| [ZIPFoundation 0.9.21](https://github.com/weichsel/ZIPFoundation/tree/e7048f0569f0ba37df26f8357f560b9d25e9a284) | Swift in-memory archives, fixed entry names and independent CRC round-trip tests. No need to stage a report directory in a seller’s account. | [Vendored source](../Vendor/ZIPFoundation) and [MIT notice](../THIRD-PARTY-NOTICES.md). SwiftPM uses the upstream source files directly. Apple's compression library is supplied by macOS. |
| [Stats](https://github.com/exelban/stats/tree/623dbb9e71541cd00d06fa603776bc0616016a67) | NVMe SMART interface declaration and identifiers, battery conventions and selected SMC read layout and sensor assignments. MacCheck has its own command restrictions, model checks, validation, parser tests and cancellation. | [C adapter](../Sources/ProbeSMART), [optional sensor reader](../Sources/MacCheckCore/ProbeSensors.swift) and [MIT notice](../THIRD-PARTY-NOTICES.md). |
| [Apple open source](https://github.com/apple-oss-distributions) | [IOKitUser](https://github.com/apple-oss-distributions/IOKitUser) and [XNU](https://github.com/apple-oss-distributions/xnu) describe the system interfaces used for power, CPU, VM, pressure and caching. | macOS supplies these libraries. No Apple kernel or driver implementation is redistributed. |

The original application, command-line fallback, tests and documentation use the [MIT license](../LICENSE). The app bundle also includes the [third-party notices](../THIRD-PARTY-NOTICES.md).

## Projects reviewed for design and compatibility

| Project | Decision |
| --- | --- |
| [SMCKit](https://github.com/beltex/SMCKit), [iSMC](https://github.com/dkorunic/iSMC) | Compared the older Intel SMC implementation and the breadth of sensor support. Limit this app to fixed, optional, read-only channels. Missing or undocumented data remains uncertain. |
| [macmon](https://github.com/vladkens/macmon), [mactop](https://github.com/metaspartan/mactop) | Reviewed real-time monitoring and Apple silicon telemetry. Private IOReport interfaces have compatibility costs. MacCheck uses system counters and power limits where available, without a server or resident agent. |
| [smartmontools](https://github.com/smartmontools/smartmontools) | Reviewed Darwin drive discovery and SMART availability. No smartctl binary, SMART configuration commands, privileged installer or GPL source is included. |
| [fio](https://github.com/axboe/fio), [Memtest86+](https://github.com/memtest86plus/memtest86plus) | Considered sequential versus random access, readback and the difference between a process allocation and a boot-time memory test. The bounded Swift workloads have distinct metrics. |
| [battery](https://github.com/actuallymentor/battery), [Macharge](https://github.com/thecoolersyn/Macharge) | Compared power telemetry and charge-control features. No limit changes, fan control or battery calibration is necessary for a purchase inspection. |
| [MacVerify](https://github.com/stevenjx/MacVerify), [MacBook buying guide](https://github.com/JoneFung/macbook-buying-guide) | Compared inspection coverage and buyer guidance. The checklist and decision rules here are specific to MacCheck. The ownership steps rely on Apple's transfer, deployment and activation guidance. |

None of the projects in the second table is a runtime dependency. They do not endorse MacCheck. This survey covers the tools most relevant to an in-store MacBook inspection.

## Documentation and quality checks

The [shop checklist generator](tools/shop-card.py) uses [ReportLab](https://www.reportlab.com/) and [Liberation Fonts](https://github.com/liberationfonts/liberation-fonts). We checked the printed QR destination with [ZXing-C++](https://github.com/zxing-cpp/zxing-cpp), shell scripts with [ShellCheck](https://github.com/koalaman/shellcheck) and workflows with [actionlint](https://github.com/rhysd/actionlint). None of these tools needs to be installed on the MacBook.

## Updating a dependency

Check the exact upstream revision, license and security advisories. Record the revision and modifications in the notices. Re-run both architecture tests, malformed-input and redaction fixtures, independent ZIP verification and the signed package checks. A dependency that adds a network call, installer, privileged helper or security-setting change requires a new privacy and design review before inclusion.
