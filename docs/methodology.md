# Interpreting an inspection

A useful decision needs three kinds of evidence. First check the identity and the seller’s authority. Then inspect the actual hardware and run the tests you can safely perform. Price only the configuration and condition you can support with evidence.

[Measurement methods and supported models](probes.md) · [Workload design and limits](benchmarks.md) · [Manual checklist](manual.md) · [Privacy](../PRIVACY.md)

## Reading a result

| Label | Meaning |
| --- | --- |
| Observed | The system supplied a measurement or status. There may be no sensible pass threshold. |
| Passed | A specific automatic assertion succeeded, for example verified memory readback. |
| Manually verified | A buyer recorded a pass or entered the corresponding Apple Diagnostics result. |
| Warning | Investigate a mismatch, degraded reading, history indicator or other uncertainty. |
| Failed | A test failed, a buyer recorded a fault or an important restriction was detected. |
| Inconclusive | Available evidence is insufficient, contradictory, interrupted or outside supported parsing rules. |
| Unsupported | This host or interface cannot supply the requested result. |
| Skipped | The buyer declined or a prerequisite prevented the test. |
| Untested | No result is recorded. |

Confidence is qualitative. High denotes a well-defined direct signal, medium a limited reading or observation and low an uncertain interpretation, estimate, prior report or gap. Confidence is independent of severity. For example, a positive local management indication merits stopping to verify a release even if a seller expects it to be resolved.

## Seller discrepancies

Use the **Seller details** page before or after a scan. These are buyer-entered claims. Invalid fields are called out and excluded. The report retains each accepted claim separately from the measured values.

- Model family, nominal display class and year use the available catalog name. The chip comparison preserves distinctions such as M3 and M3 Pro. Compare the exact identifier and regional sales part number when supplied. Some Intel identifiers cover several years.
- CPU and GPU counts and memory use the reported whole numbers. A marketed disk is compared with the internal physical disk in decimal GB using a 10% tolerance for units and provisioning. For 1 TB enter 1000. Usable space after formatting is a different quantity.
- A battery listing is compared to the macOS maximum-capacity reading within two percentage points and to the observed cycle count within three cycles. These project tolerances allow for use since listing. A raw capacity ratio is unsuitable for verifying a macOS health claim. Investigate discrepancies against the listing date and any service receipt.
- The claimed serial is compared locally when both values are available. A mismatch blocks payment. A matching serial, case and invoice still cannot exclude a swapped board, copied identity or incomplete ownership transfer.
- Warranty, prior repairs, condition and accessories require human verification. Check [Apple coverage](https://checkcoverage.apple.com/) and service records with the owner. Local configuration comparisons are described in [the model matrix](probes.md#model-coverage).

## When to stop

**Do not pay** overrides every price and score. Examples include enabled Activation Lock, MDM or ADE enrollment, serial conflicts, failed critical transfer checks, unsafe physical findings, serious Apple Diagnostics codes, unrecovered media errors and incorrect CPU, GPU, disk or memory output. A soft battery, pressure or thermal stop is a reason to investigate under safe conditions. A stop alone does not identify the failing component.

**Ownership checks pending** holds payment until the buyer completes all required steps. In particular, a healthy-looking, already configured desktop says little about whether the computer will demand Remote Management after reset. Have the seller back up and erase it using Apple’s process and remain online through activation and Setup Assistant. Require an organization to release former corporate assets. See [the handover checklist](manual.md). Never try to remove a restriction yourself.

## Condition score

The [scoring code](../Sources/MacCheckCore/Assessment.swift) treats identity as a prerequisite. An overall score is withheld for a partial scan, a critical finding, an unresolved hardware configuration conflict, missing local MDM or ADE status, an omitted Activation Lock check or any outstanding required ownership observation. A Quick Scan by itself cannot earn a score.

A complete evaluation also needs the model, chip, memory and disk size, battery health, cycles and condition, verified CPU and Metal results, memory patterns, four disk transfer measurements with readback, and thermal evidence during both CPU and GPU work. It requires core body, screen, keyboard, trackpad, audio, camera, Wi-Fi and USB inspections and a conclusive assessment in each of the 11 condition areas. In a clean inspection, the Apple Diagnostics result is often the missing evidence in Reliability. Record only results you witnessed.

| Contribution | Area verdict |
| ---: | --- |
| 1 | Passed or manually verified |
| 0.5 | Warning |
| 0 | Failed |

Each of battery, CPU, graphics, memory, storage, thermals, security, reliability, display, peripherals and physical condition counts once. Failed takes precedence over warning, and warning over a positive result. Divide total points by 11, multiply by 100 and round to the nearest integer. A critical issue hides the number entirely. An area can still have open, model-specific checks. Read those before relying on any number.

This screening rule cannot predict future failure. Do not multiply the market value by this percentage. No score means a named prerequisite remains unresolved. A complete report can still say **Review before negotiating** or **Ready for a price check**. MacCheck cannot certify a sale.

## Fair price and negotiation

Use the redacted `report.json` and `ai-analysis-prompt.md` together on your own device. Ask for dated citations in your country, city and currency. Prefer comparable completed transactions with the same chip tier, size, memory, storage, warranty and condition. Keep asking prices separate. Price a worn battery, missing charger, damaged panel or unreliable port using a real quote. Avoid counting wear twice if it is already reflected in the comparables.

The prompt requests fair value, an opening offer, a target and a maximum walk-away price, as well as the unanswered questions and a final recommendation. If adequate comparables are absent, the correct answer may be **INSUFFICIENT EVIDENCE**. No discount makes an unresolved ownership restriction safe.
