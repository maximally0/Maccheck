# Privacy

MacCheck runs a local inspection with the computer owner's permission. No account, analytics, tracking, crash reporter, ad service, update check, report server or AI integration is built in. There is no persistent helper. It does not request an administrator password, Full Disk Access, Input Monitoring, Accessibility control or Screen Recording.

## What MacCheck reads

- The scan can read model, part and serial numbers, hardware and firmware configuration, power, performance, memory, storage, thermal state, connected-device counts, local network state, link quality, enrollment and OS security indicators. Exact system queries are described in [probe methods](docs/probes.md).
- Some system tools return more data in memory, such as profile identifiers, attached accessory names or network addresses. MacCheck selects specific fields and drops the raw output. The registration and hardware queries do not require opening your documents, browser history, email, photos or Apple Account.
- Reliability checks count selected diagnostic reports by filename pattern and date. A narrow kernel-log query looks for previous shutdown cause integers. It does not export crash files, names, messages, paths or process lists.
- The keyboard tester uses a set of key positions delivered to its focused view. It never records text, keystroke order or passwords. The trackpad tester draws a temporary trail. Neither the highlighted positions nor the trail goes into the report.
- Microphone level and camera preview are separate opt-ins and require macOS permission. The app stores no audio, still images or video. Stop them at any time. A short synthesized speaker test plays locally at the Mac’s current volume. Start quietly.

## Storage and deletion

The session normally lives in memory. New Inspection and quitting discard the current session after any applicable confirmation. No automatic checkpoint is made. Benchmark writes use a small private temporary file, unlinked before data is written. The command-line fallback uses a private temporary folder and removes it on normal exit and handled interruption. A crash, forced process termination, an OS log or a backup can leave traces outside the application's control.

**Export** writes a ZIP you choose. Select a new filename on your own trusted drive. A ZIP is not encrypted. A folder synced through iCloud or another provider can upload a file without MacCheck’s involvement. Delete unwanted ZIPs and extracted copies yourself, then empty the relevant Trash if appropriate. Finder, macOS privacy settings and your browser can retain recent locations, camera or microphone permissions and download history. The owner controls these settings.

## Sharing

| Content | Default native export |
| --- | --- |
| Hardware results, clock time, model, sales part number, benchmark samples and warnings | Included when available |
| Structured seller information, price, currency, country, city, repair and accessory selections | Included as entered after format checks |
| Manual check states, documented Apple Diagnostics codes and unresolved ownership steps | Included |
| Device, battery, adapter and claimed serial numbers | Removed or replaced with `[redacted]`. The result of a comparison can remain. |
| Free-form seller text and check notes | Omitted |
| Raw utility output, personal paths, SSIDs, network addresses, account names, photos, audio or video | Excluded by design |

You can opt into identifiers and notes separately at each native export. Obtain permission before creating a private copy. Optional text masking is best effort. Never enter personal information, authentication data or invoice images into a report. Inspect imported text and all files before sharing. A precise configuration and a location may still be identifying.

The shell utility only makes a limited redacted report. Neither version uploads results. Opening a clearly labelled Apple link opens your browser and may contact Apple. The coverage lookup requires you to supply a serial manually. Online setup, Apple Diagnostics, macOS security checks and any external AI service have their own privacy practices.

Use **your own device** to share a reviewed, redacted `report.json` and `ai-analysis-prompt.md`. A third party will receive anything you choose to upload. Do not post reports in public GitHub issues. See [security reporting](SECURITY.md) if a report exposes unexpected data.
