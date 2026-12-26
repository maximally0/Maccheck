# Building and releasing MacCheck

For a purchase visit, use the [first-time guide](first-mac.md) and [release downloads](https://github.com/maximally0/Maccheck/releases/latest). These instructions are for maintainers.

## Local build

Use a Mac with a current Xcode, its selected command-line tools and sufficient disk space. macOS supplies SwiftUI, Metal, AVFoundation, IOKit, SystemConfiguration and CoreWLAN. All third-party Swift source is vendored. The developer verification scripts also use Python 3. You can open `Package.swift` in Xcode or run the following in the checkout.

```sh
swift test
swift build -c release --product MacCheck
scripts/check-cli.sh
scripts/package.sh
python3 scripts/verify-downloads.py dist "$(./maccheck-cli.sh --version)"
```

The packaging command requires a new or empty `dist` directory. Move any prior output aside yourself so there is no accidental replacement. For local media-permission testing launch `dist/MacCheck.app`. An unbundled SwiftPM executable has no packaged usage descriptions.

The package script builds arm64 and x86_64 separately, verifies the two slices, combines them with lipo and creates an ICNS icon. It adds Info.plist, the privacy manifest and license notices. The optimized executable has no CI capture entry point. Each app is signed, checked for non-system local library paths and checked using codesign. Matching builds must stay running in the startup smoke test.

The universal ZIP is created with ditto, tested, expanded and verified. Both disk images are created with hdiutil, verified, mounted read-only and checked against their staged executables. A separate reader checks the Mach-O deployment targets, executable permissions, metadata, ZIP paths, signature commands and disk image trailers. A signature command by itself cannot authenticate a developer.

For an independent rebuild, open [Test MacCheck](https://github.com/maximally0/Maccheck/actions/workflows/ci.yml) and select **Run workflow** on the main branch. Choose the host architecture and enter an existing tag such as `v1.0.1`. The job checks out that tag, compares the version, logs the commit ID and runs the suite, live UI checks and packaging. This read-only workflow never publishes, modifies a release or receives Developer ID credentials. Its `maccheck-distribution` artifact uses ad hoc signatures. A cross-compile confirms the presence of the other architecture. Starting that architecture still needs a matching host.

| Local output | Public release |
| --- | --- |
| `dist/MacCheck.app` | Standalone universal app, distributed inside both the ZIP and universal disk image |
| `dist/MacCheck-arm64.dmg` | Apple silicon only |
| `dist/MacCheck-universal.dmg` | Apple silicon and Intel |
| `dist/MacCheck.app.zip` | Universal app, no installer |
| `dist/maccheck-cli.sh` | Independent Bash script |
| `dist/SHA256SUMS.txt` | Checksums of the four downloadable payloads |

## Signing and notarization

By default the script applies an ad hoc signature with the hardened runtime and camera and audio-input entitlements. This provides no Apple Developer ID or notarization. A downloaded build can be blocked by Gatekeeper. Read the [safe launch instructions](first-mac.md#4-open-maccheck). Never remove quarantine attributes or disable a system protection.

For a Developer ID release, have the team provision a valid **Developer ID Application** signing identity and a notarytool profile on the build host. Follow [Apple’s Developer ID guidance](https://developer.apple.com/developer-id/) and [notarization instructions](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Set `MACCHECK_SIGN_IDENTITY` to its exact name and `MACCHECK_NOTARY_PROFILE` to the stored profile before running `scripts/package.sh`. Both apps and both disk images must be accepted, stapled and validated. The app inside the ZIP is stapled before archiving.

The [tag workflow](../.github/workflows/release.yml) reads optional secrets only in the macOS packaging step. All six are needed for official signing. They are never supplied to pull-request jobs.

| GitHub Actions secret | Expected value |
| --- | --- |
| `DEVELOPER_ID_P12_BASE64` | Base64 of the exported Developer ID Application identity and key |
| `DEVELOPER_ID_PASSWORD` | Password for the export |
| `MACCHECK_SIGN_IDENTITY` | Exact Developer ID Application identity name |
| `ASC_KEY_BASE64` | Base64 of the team's App Store Connect API private key |
| `ASC_KEY_ID` | API key ID |
| `ASC_ISSUER_ID` | Team issuer ID |

Use GitHub's encrypted Actions secrets interface. Do not commit the identity, key, certificate archive or password. [The CI wrapper](../scripts/ci-release.sh) uses an ephemeral keychain and temporary files on a disposable runner. It removes them on exit. Without credentials the release is explicitly labelled ad hoc. A partially configured signing set fails the build.

## Checks before tagging

1. Review source and notices. Update `MacCheckVersion.app` in [Models.swift](../Sources/MacCheckCore/Models.swift), both bundle version fields in [Info.plist](../Resources/Info.plist), the script version and the documentation. Bump schema and benchmark revisions when their respective meanings change.
2. Run both architecture suites. Review the [live Standard](../.github/workflows/standard-integration.yml) and [extended workloads](../.github/workflows/extended-integration.yml) logs on GitHub Actions after relevant changes. They can also be started with **Run workflow**. Verify actual completions and any safety skips. A virtual runner is unsuitable for judging laptop performance.
3. Inspect the `maccheck-screens` artifact. The debug app renders its own window. Check every image for a fully drawn interface, readable text and privacy before updating documentation. Use the GitHub Actions test distribution to rehearse a fresh launch with a consenting owner. See [validation and field checklist](validation.md).
4. Use a new version tag on the reviewed main commit. The commands below illustrate the first published version. Never move or reuse a published tag.

```sh
git tag -a v1.0.1 -m "MacCheck 1.0.1"
git push origin v1.0.1
```

A matching `vMAJOR.MINOR.PATCH` tag starts a clean macOS build. Tag and product versions must agree. The release checks require a real Quick Scan, a live chart, cancellation of a CPU test after at least ten samples and reopening the saved partial report with no score. A second Intel runner downloads the exact ZIP, checks all checksums, confirms the two architectures and starts the bundled app. After those checks an Ubuntu publishing job revalidates every checksum. Only that job receives repository write permission. It creates one GitHub Release with the five named files. Existing releases are never updated by these scripts.

After publishing, select **Run workflow** in [Check published downloads](../.github/workflows/check-downloads.yml) on the main branch and enter the published tag. This independently downloads the public assets without a GitHub login on Intel and Apple silicon. It checks the files, mounts each DMG read-only, compares the universal app with the ZIP and starts each compatible executable. This does not simulate a quarantined Finder launch.

Also compare the [download buttons](../README.md) with the assets served from GitHub. Download all five files into an empty directory and run `python3 scripts/verify-downloads.py /path/to/files 1.0.1` on the developer computer. Keep a record of any deployment or hardware limitations. For fixes to a public release, publish a new version.
