# Workloads and safety

MacCheck measures this Mac running a small set of repeatable jobs. It checks the computed answers, copied memory and temporary file contents as well as timing them. A passing verification means the **tested output** matched. A raw speed by itself cannot establish that the machine is healthy.

If you stop midway or a safety limit interrupts a test, the partial report retains completed sampling windows. An unfinished phase is marked inconclusive and excluded from reference comparisons. A temporary file write counts only after the matching readback has passed.

## Before applying load

1. Ask the seller for permission. Skip workloads on a swollen, wet, unusually hot or unstable computer. Run the quick checks first.
2. Put the Mac on a hard surface with clear vents. Use a suitable power adapter for the performance runs. Ask the seller to pause unrelated work.
3. Let the Mac cool and note Low Power Mode. Keep screen brightness fixed and avoid starting other programs. Check the surroundings for anything that could block airflow.
4. Leave the battery test until last. Unplug USB-C power, charging displays, docks and MagSafe only with permission. Keep the screen awake by moving the pointer occasionally, leave the lid open and reconnect power afterwards.

### Test budgets

| Test | Standard | Forensic | Measured scope |
| --- | ---: | ---: | --- |
| CPU | 90 s | 420 s | One thread for the first fifth, then up to 32 active logical threads |
| Metal | 60 s | 360 s | Equal compute and offscreen rendering intervals on the default GPU |
| Memory | About 10 s | About 30 s | At most 64 or 128 MiB of test pages respectively |
| Temporary file | 3 passes | 7 passes | 64 MiB file. At most 204 or 476 MiB of application writes respectively |
| Optional discharge | 10 min if selected | 10 min if selected | Light CPU duty cycle and observed charge change |

Quick Scan has no default workload. Selecting an individual workload outside Forensic uses the standard budget. Time estimates exclude manual checks, setup, system delays and stops. The storage limits count application payload, not filesystem metadata or SSD write amplification. Storage duration depends on the device.

### What stops a test

- MacCheck checks for cancellation between batches and samples system state about once a second. A temporary dispatch source also records brief memory pressure warnings between polls. Serious or critical macOS thermal pressure, elevated memory pressure, a reported battery temperature of at least 45 °C, an exposed CPU or GPU sensor at 105 °C or higher, or an unplugged charge at or below 20% ends the workload. These conservative screening limits are project choices.
- A mismatch in verified data, a Metal execution failure, a five-second timeout waiting for a GPU command, an I/O fault or a test exceeding its time budget stops further load. An already issued device operation can finish after cancellation. The elapsed-time limit is cooperative, so a stalled operating system call can delay a stop.
- A critical hardware result from an earlier check blocks load. A lock or enrollment flag still blocks an unconditional purchase recommendation even when the seller authorizes hardware tests.
- An interruption leaves completed results in the inspection. Review missing or incomplete tests separately. A high temperature, low charge, full disk or cancelled run alone does not prove a defect.

## What the numbers mean

### CPU

A deterministic 32-bit integer chain runs in blocks of 262,144 iterations. Each block's result is checked against a precomputed scalar answer for its seed. MacCheck uses one worker for single-thread throughput, then a concurrent dispatch loop for multiple workers. macOS assigns physical cores and thread priorities. The app makes no claim that a thread stayed on a particular performance core.

The unit is millions of loop iterations per second. Approximately one-second windows use monotonic uptime. Short batches allow safety checks and cancellation between windows. The CPU load graph data in the report uses system-wide user, system, nice and idle tick deltas. It includes other programs. A brief pre-test sample helps flag busy conditions.

Where available, the report lists the declared CPU clock and the lowest power-management speed and scheduling limits observed during the CPU and GPU runs. Less than 100% indicates a policy limit. Heat, charging or power settings can explain it. MacCheck flags a possible link to heat only if it observed a limit and elevated pressure together. It cannot establish causation.

The report's thermal pressure samples use 0 for nominal, 1 for fair, 2 for serious and 3 for critical. The app records pressure at the start, roughly every second under load and at the end. Extra safety checks can add samples. Unknown readings are omitted.

macOS does not consistently expose live per-core frequencies or die temperatures via public APIs. When the initial scan finds mapped CPU, GPU or fan sensors, MacCheck checks them again about every five seconds during workloads. The reported peak uses the highest exposed sensor at each observation. Legacy sensor names and units are model-dependent, so these values have low confidence. Read-only AppleSMC telemetry is a separate opt-in. Only an explicitly selected probe with usable readings can enable its periodic sampling. Mapped values are labeled separately from legacy I/O Registry values and have low confidence.

### Metal compute and rendering

The app compiles its own small Metal shaders through the installed OS. No developer tools or downloaded code are involved. A compute dispatch runs 262,144 lanes with 128 integer rounds each. The rendering workload draws a changing RGB test pattern to a 1024 × 1024 RGBA8 texture and copies it back to CPU-readable memory. It measures offscreen throughput, independent of the display refresh rate.

One command buffer is outstanding at a time. An independent Swift calculation verifies the full output of the first command in each sampling window and 32 rotating positions on subsequent commands. Compute rates include dispatch and validation. Frame rates also include readback. Mean command execution time is shown separately when Metal supplies valid GPU timestamps. Driver-reported utilization is included only if the selected GPU publishes the percentage.

A second GPU, display cable, panel fault or brief visible artifact can escape these tests. Use the full-screen display checks as well.

### Memory

The initial snapshot reports physical RAM, free plus inactive pages, system memory pressure and swap where available. Inactive memory may require paging to reclaim. The test requires at least 512 MiB of estimated headroom. The buffer is capped by the smallest of 1/64 of total memory, 1/8 of estimated headroom and the selected test budget, rounded down to whole MiB. If pressure telemetry is missing, the cap falls to 32 MiB. A budget below 16 MiB skips the allocation.

The test writes and checks every allocated word with zeroes, ones, alternating bits, an index-dependent pattern and its complement. Forensic repeats the six patterns three times. The bandwidth test copies between the buffer halves with a 64-byte offset to avoid whole-page remapping, then verifies each copy. Payload GiB/s excludes comparison time and includes cache effects. The application cannot lock down physical placement, test all RAM or establish an absence of intermittent memory faults. Existing swap usage can be normal.

### Storage

MacCheck checks for an internal, local temporary volume and at least 2 GiB of free space before writing. A newly created, owner-only file is unlinked **before the first write**. It is held only by a private file descriptor. Closing the descriptor on success, error, cancellation or process exit reclaims the space. There is no raw disk write, partition operation, personal file read, or administrator request.

Each pass writes and reads 64 MiB sequentially in 1 MiB requests. It then writes and checks 1,024 distinct pseudorandom 4 KiB pages. Each page has a position and pass tag. Every read is compared with its expected bytes. The file descriptor requests `F_NOCACHE`. If the OS declines the request, the test is skipped.

Rates use the duration of the I/O calls, excluding data generation and verification. Write rates include one `fsync` per write phase. The p50 and p95 latencies measure individual random requests without that final flush. The latency series gives the p95 for each pass. Queue depth is one. The short bounded run measures the filesystem path and may be affected by lower-level caches, encryption, APFS and free space. It cannot establish raw NAND speed, sustained performance after exhausting a large SSD cache or whole-disk integrity.

### Battery

Start above 30% with external power disconnected. The test targets 50 ms of verified work on one thread per 250 ms. It records charge about every five seconds and calculates mean power from valid negative-current and positive-voltage samples. The screen, radios and other apps contribute to the draw.

A projection requires at least 110 observations across 600–630 seconds, no gap over 12 seconds, stable monitored conditions, an orderly decrease of 3–15 percentage points, a midpoint within one point of a linear trace, and no single step larger than two points. Sleep, charging, a power-source change or an implausible jump interrupts the test or suppresses the estimate. MacCheck checks [display sleep](https://developer.apple.com/documentation/coregraphics/cgdisplayisasleep(_:)) without capturing screen contents or modifying lock settings. A small change on an efficient Mac often produces **Insufficient data**.

For a drop of D points over H hours, the reported 100% to 20% range runs from 80H/(D+1) to 80H/(D−1). This quantization range accounts only for rounded gauge readings. Real workloads, background activity, battery calibration and non-linear discharge can put actual runtime outside it.

## Comparing two Macs

The per-run summary uses the median, population standard deviation divided by the mean, and the percentage change from the first third's median to the last third's median. A decline of at least 20% across six or more samples merits a retest. An automatic decline warning is restricted to known active cooling, AC power, stable nominal conditions, Low Power Mode off, no CPU policy limit, and initial CPU use no higher than 20%. The thresholds are screening rules. A fanless Air can slow normally under sustained use.

### Reference database

The [bundled database](../Sources/MacCheckCore/BenchReference.swift) is a versioned set of typed records shipped with the app. Version 1.0 has **no qualifying cohorts**. The tests contain synthetic fixtures solely for verifying the matching rules. No invented score or average is used. The app reports raw results with comparison unavailable until equivalent independent data exists.

To contribute a cohort, document the measurement protocol, permission to aggregate and redistribute, the source link, MacCheck version and test profile. Use the optimized release build. Supply at least 20 independent machines under the same conditions, a positive median and an observed 10th percentile for the exact metric and unit. Publish de-identified aggregates with an HTTPS source. Document how multiple runs per machine were combined. Increment the database revision when changing records. Do not submit serial numbers, raw private reports or screenshots of personal information.

Matching requires model identifier, chip, host and process architectures, CPU groups, active logical thread count, GPU cores and tested GPU where relevant, RAM, memory workload size, storage capacity and reported model, cooling, power source, Low Power Mode, thermal state, OS version and build, background activity band, test profile and benchmark version. A missing dimension, changing policy, busy system, power saving, elevated thermal state, debug build or ambiguous match suppresses comparison. A result below a qualified cohort's 10th percentile prompts a retest. It cannot establish a hardware failure.

## Implementation sources and audit

- Apple documents [Metal compute](https://developer.apple.com/documentation/metal/performing-calculations-on-a-gpu), [shader compilation](https://developer.apple.com/documentation/metal/mtldevice/makelibrary(source:options:)) and [command timestamps](https://developer.apple.com/documentation/metal/mtlcommandbuffer/gpuendtime).
- Apple documents [thermal pressure](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property), [Low Power Mode](https://developer.apple.com/documentation/foundation/processinfo/islowpowermodeenabled), [CPU power limits](https://developer.apple.com/documentation/iokit/1557079-iopmcopycpupowerstatus) and [memory pressure events](https://developer.apple.com/documentation/dispatch/dispatchsourcememorypressure).
- Apple's open-source XNU definitions describe [power policy](https://github.com/apple-oss-distributions/xnu/blob/main/iokit/IOKit/pwr_mgt/IOPM.h), [CPU counters](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/mach/host_info.h), [virtual memory](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/mach/vm_statistics.h), [memory pressure](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_memorystatus_notify.c), [swap](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/sysctl.h) and [file caching controls](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/fcntl.h).
- [Stats](https://github.com/exelban/stats) (MIT) provided a cross-check on the use of CPU tick deltas, pressure and swap counters. The benchmark avoids private IOReport frequency interfaces and fan control. [fio](https://github.com/axboe/fio/blob/master/HOWTO.rst) and [Memtest86+](https://github.com/memtest86plus/memtest86plus) informed the distinction between workload types and the limitations of application-level memory tests. The optional sensor probe reuses the Stats packet layout and selected sensor mappings under its MIT terms. See the [third-party notices](../THIRD-PARTY-NOTICES.md). No fio or Memtest86+ code or executable is included.

### Reproducing the tests

On a development machine run `swift test --filter Bench`. Tests cover cutoff behavior and cancellation, integer and shader reference calculations, bit-error detection, allocation caps, an actual bounded temporary file round trip, cleanup after interruption, endurance uncertainty and reference rejection. Short test runs inject labeled telemetry fixtures. On macOS the suite also checks native telemetry and attempts a short Metal dispatch if the runner exposes a GPU and safe conditions. A successful build or a skipped Metal test provides no evidence about a physical MacBook's battery, thermals, panel or sustained GPU behavior.

On a disposable Linux test machine with adequate headroom, developers can opt into two longer timing and cleanup checks with `swift test -c release -Xswiftc -DMACCHECK_LONG_TESTS --filter BenchSustainedTests`. These run for about 12 minutes, use up to two CPU workers and a 64 MiB memory test buffer, and write 204 MiB to an unlinked temporary file. The ten-minute discharge loop uses synthetic battery readings. These checks validate control flow and cleanup only. They do not yield MacBook performance data.

On a Mac with permission, run `MACCHECK_STANDARD_INTEGRATION=1 swift test -c release --filter BenchStandardIntegrationTests` for the full public Standard Inspection pipeline. It starts with real read-only probes and observes all safety cutoffs. This uses the standard CPU, Metal, memory and 204 MiB temporary write budgets shown above. The test prints completion and unavailability summaries without raw values. Add `MACCHECK_SMC_INTEGRATION=1` only with separate permission for the optional read-only AppleSMC sensor check. An unsafe state skips remaining workloads. A data verification mismatch fails the test. Neither camera nor microphone nor battery discharge is part of this test.

For extended runtime verification on a suitable Mac or hosted macOS runner, use `MACCHECK_EXTENDED_INTEGRATION=1 swift test -c release --filter BenchStandardIntegrationTests` instead. It applies the Forensic CPU, Metal, memory and 476 MiB write budgets to the real machine. It excludes discharge, the optional AppleSMC probe and filesystem verification even if the SMC variable is present. No simulated battery readings are used by either macOS integration test.
