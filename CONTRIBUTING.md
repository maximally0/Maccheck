# Contributing to MacCheck

Start with the buying question a change answers. For a new probe, describe what a buyer can infer, what they cannot infer, its source, OS and hardware coverage, and what happens when access is missing.

## Development on a Mac

1. Install a current Xcode and select its command-line tools. Developers need Swift 5.9 or later. Buyers need only the packaged app and macOS 13 or later.
2. Open `Package.swift` in Xcode or run the commands below from the checkout.
3. Use [the packaging guide](docs/releases.md) for a real bundle with its icon, privacy usage strings and entitlements. Use that bundle for media testing.

```sh
swift test
swift run MacCheck
scripts/check-cli.sh
```

The shell test harness uses Python 3 on the development host. Distributed diagnostics never invoke Python. On Linux with Swift and zlib development headers, `swift test` exercises portable logic and `python3 scripts/test-cli.py` runs the shell fixtures. Linux cannot validate AppKit, macOS permissions, IOKit or Metal.

## Pull requests

- Keep an inspection local. Do not add a network request, updater, telemetry, elevated helper, drive modification, automatic upload or access to a seller’s files.
- Use typed system calls or fixed executable paths and argument arrays. Never execute buyer text or interpolate it into a command. Cap time, output, allocation and writes. Check cancellation and test cleanup.
- Supply clearly labelled synthetic fixtures for positive, negative, missing, malformed and conflicting evidence. Test redaction in **every** exported format. Never check in real serials, invoices, account data, SSIDs, crash files or credentials.
- Add an authoritative link for model or Apple Diagnostics changes. Include an exact upstream revision, attribution and license for reused material. Keep runtime dependencies bundled and review their privacy implications.
- For changes in benchmark meaning, increment the benchmark version. Follow the [reference data protocol](docs/benchmarks.md#reference-database). Never turn development-host timings into an expected value.
- For visible changes check light and dark appearance, keyboard focus, VoiceOver labels and smaller laptop windows. Confirm actions that need permission remain explicit. Share only real, reviewed screenshots from a clean test account.
- Describe machines actually used and tests actually run. Distinguish simulation, virtualized runners and physical hardware. Document anything left unverified.

A hardware compatibility report is valuable even if a reading was unavailable. Include model identifier, chip family, macOS version, MacCheck version and a short description of the discrepancy. Keep serials and free text private. Follow [SECURITY.md](SECURITY.md) for vulnerabilities.
