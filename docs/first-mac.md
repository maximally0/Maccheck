# Your first MacBook inspection

[Download the universal disk image](https://github.com/maximally0/Maccheck/releases/latest/download/MacCheck-universal.dmg) · [All downloads](https://github.com/maximally0/Maccheck/releases/latest) · [One-page checklist](shop-card.pdf?raw=true) · [Hands-on checklist](manual.md) · [Back to MacCheck](../README.md)

**If the seller is waiting**, start with Quick Scan. Verify what the Mac actually is, check the battery and look for management or locks. Save your results to your own drive. Keep payment on hold until the seller shows you an unrestricted online setup after a reset.

## 1. Before the visit

- Bring a blank USB drive formatted for both Mac and PC, such as exFAT. Bring a USB-C adapter if needed. Keep a copy of the download and its checksum on the drive in case the shop has poor Wi-Fi.
- Have your phone, the original listing, a trusted hotspot and the cables or accessories you care about. Do not log in to your email, AI account or Apple Account on a seller’s machine.
- Ask permission to run an inspection, plug in accessories and take away a redacted report. The seller should save their work. Agree on a transfer, a written receipt and a remedy if management or a lock appears later.
- Before powering or charging the Mac, look for **bulging, liquid, burning smells, exposed glass or damaged cables**. Stop if anything looks unsafe. Do not press down a swollen battery.

## 2. Find your way around macOS

| What to find | Where it is |
| --- | --- |
| Apple menu | The  at the top left. Click it, then **About This Mac**. Check that macOS is version 13 or later. |
| Chip or processor | “Chip Apple M…” or “Apple A…” means Apple silicon. “Processor Intel…” means Intel. The universal download covers both. |
| Finder | Click the blue smiling face in the row of icons at the bottom, called the Dock. Select **Downloads** on the left. |
| Command | The key marked ⌘ beside the space bar. Hold it while tapping the second key of a shortcut. |
| Click, open, scroll | Press the trackpad once to select, twice quickly to open a file. Slide two fingers to scroll. |
| Search | Press ⌘ and the space bar together. Type an app name and press Return to open it. |

## 3. Download and verify

1. In Safari, visit [github.com/maximally0/Maccheck](https://github.com/maximally0/Maccheck). Click **Download MacCheck**. Or open [Releases](https://github.com/maximally0/Maccheck/releases/latest), expand **Assets** and click **MacCheck-universal.dmg**. Skip the green **Code** menu and the two **Source code** links.
2. On the same release, open [SHA256SUMS.txt](https://github.com/maximally0/Maccheck/releases/latest/download/SHA256SUMS.txt). Save the line ending in `MacCheck-universal.dmg` on your phone. Make sure both files are from the same version.
3. To check your copy, use ⌘ Space, type `Terminal`, then press Return. With the seller’s permission, type this command and press Return. It only calculates a checksum for the download.

   ```sh
   /usr/bin/shasum -a 256 "$HOME/Downloads/MacCheck-universal.dmg"
   ```

   If the name differs or the file is on your drive, type `/usr/bin/shasum -a 256 ` with a space at the end, drag the downloaded file from Finder into Terminal and press Return. Compare all 64 characters to the same filename in the release. Stop if they differ. The check detects a changed download. It cannot vouch for the release publisher or a compromised computer.

## 4. Open MacCheck

1. In Finder → Downloads, double-click **MacCheck-universal.dmg**. A DMG behaves like a temporary drive. If its window does not appear, click **MacCheck** under Locations in Finder.
2. Double-click the teal **MacCheck** app inside. On a seller’s Mac you can run it from this window. Leave the disk image open. Installing into Applications is optional and needs permission. For the ZIP, double-click **MacCheck.app.zip** to expand it, then open **MacCheck**.
3. Read the release’s signing notice. The initial release uses an ad hoc signature without Apple Developer ID or notarization. If macOS cannot verify the developer, close the warning. Only if you and the owner trust this exact verified copy, open ** → System Settings → Privacy & Security**, scroll to **Security**, locate the MacCheck message and choose **Open Anyway**. The owner handles any macOS confirmation themselves. Follow [Apple’s instructions](https://support.apple.com/en-us/102445).
4. **Stop** for a malware or damaged-app warning, a management restriction, a checksum mismatch, a missing approval option or owner refusal. Do not disable Gatekeeper, SIP or any other protection. MacCheck never asks for the seller’s password. Do not change restrictions to get a test running.

## 5. Inspect this Mac

<details>
<summary><strong>See where to enter the listing and start a scan</strong></summary>

Choose **Seller details** in the left sidebar. The pale grey text illustrates what each field accepts. Those examples are not readings from this Mac. Scroll down for the accessories and optional notes.

![Seller details form with separate price, location and advertised hardware fields](images/seller.png)

Return to **Scan this Mac**. Select an inspection by clicking its row. The **Start scan** button is at the bottom right.

![The Quick Scan row selected and Start scan button visible](images/scan.png)

</details>

1. Choose **Seller details**. Enter what the listing actually promises. Use `1000` for a 1 TB disk. A model entry like `MacBook Air 13 2024` and a chip like `M3` go in separate boxes. Skip anything you do not know. You can edit the default India and INR. Keep names, addresses, logins and contact details out.
2. In **Scan this Mac**, choose **Quick Scan → Start scan**. Read the confirmation and select **Start scan** again. No installation, administrator account, subscription or developer tools are needed to run the scan.
3. Look at **Test results**. Open individual rows to see where readings came from and their limitations. **Observed** means a measurement, **Inconclusive** means you still need evidence. [Look up the model identifier](models.md) on your phone to check Apple's original specifications. If something differs, ask for the original order or a repair record.
4. If there are no serious issues, allow time for **Standard Inspection** on a hard, ventilated surface, plugged into an appropriate charger. Starting another scan in this session replaces automatic results and keeps your manual entries. Export first to keep both. **Customize tests** lets you omit a workload. Stop with **Cancel scan** or ⌘ period.
5. After the scan, select **Hands-on tests**. Use the [hands-on checklist](manual.md) to check the display, keyboard, ports, speakers, camera and body. Set each result yourself. Ask before trying sound, camera and microphone. Start with low volume. Leave unavailable checks skipped or inconclusive.
6. Select **Ownership**. Work through the paperwork with the seller. Compare the serial in About This Mac with the underside and the invoice. Use your own phone for [Apple’s coverage lookup](https://checkcoverage.apple.com/). Coverage does not prove the right to sell.
7. If Activation Lock is enabled, the owner must resolve it. Where possible, repeat the scan after they remove Find My and sign out, before erasing. A previously recorded blocker remains visible when you reopen a report. A verbal promise to fix it later is insufficient.

<details>
<summary><strong>See how to read a warning and mark a physical check</strong></summary>

This is a real Quick Scan of a virtual Mac on GitHub Actions. It cannot identify the physical laptop being sold, so MacCheck displays a red warning. If you see this message in a shop, ask to inspect the Mac in its own macOS installation. Keep your money if you cannot verify the device.

Use **Issues only** for a first look. Clear the filter to see missing and inconclusive readings too. Click the arrow at the far right of a result for its source and explanation. Keep **Show serials** off when anyone else can see the screen.

![Real Quick Scan with a virtual machine warning and a redacted serial number](images/results.png)

Under **Hands-on tests**, select a tab across the top. Click the empty circle only after you see a pass. Use the menu on the right for a failure, a skipped test or an inconclusive result. Click the pencil for a note.

![The Body tab showing the checks for swelling and safe power, each initially untested](images/hands-on.png)

</details>

## 6. Save before a restart or reset

1. Connect your own drive. Click **Review & export → Export ZIP** or press ⌘ E. During a scan you can save a partial report. Export again when the results are complete.
2. Leave both **Include private device identifiers** and **Include free-form notes** off. The redacted report still contains any price, location and structured specifications that you entered.
3. Click **Choose destination…**, select your drive under **Locations**, give the ZIP a new name and click **Save**. Check the ZIP appears there. If macOS asks for access to a removable drive, let the owner decide. Keep your inspection off the seller’s internal disk.
4. Quit with ⌘ Q. In Finder, click the eject symbol beside the drive and wait for it to disappear before unplugging it. Eject the MacCheck disk image too. Ask the owner to remove the download when done.
5. To resume after a restart, open MacCheck again, expand your own ZIP in Finder, press ⌘ O and select **maccheck-report → report.json**. Use the same MacCheck version. This restores a snapshot for adding manual checks and Apple Diagnostics codes. It cannot recover redacted information. Re-export to a new ZIP. Keep private data on your own drive.

MacCheck does not save a hidden copy. For a different Mac, press ⌘ N and start fresh. Never treat a report supplied by a seller as proof of this device’s condition.

<details>
<summary><strong>Find the Export ZIP button</strong></summary>

The button is at the top right. The same virtual test Mac has **Do not pay** and **Not scored** because the physical machine could not be verified. The two security warnings describe the test environment. MacCheck never changes those settings. A warning does not prevent you from saving the evidence.

![Review and export screen with Export ZIP at the top right and unresolved ownership checks below](images/review.png)

</details>

## 7. Finish the handover

[Run Apple Diagnostics separately](manual.md#run-apple-diagnostics-at-startup) with permission. Write down the exact codes and enter them in **Apple Diagnostics** after the restart.

The seller must back up their data and handle [Apple’s transfer process](https://support.apple.com/en-us/102773) themselves. Avoid erasing a device on somebody else’s behalf. Watch online activation and Setup Assistant through to the desktop on a trusted connection. A normal optional sign-in prompt is different from a demand for the previous owner's account.

**Do not pay** if you see Activation Lock, Remote Management, organization sign-in, postponed enrollment, an unexplained firmware or Recovery lock, or if the seller cannot show their right to sell. For a company or school Mac require confirmation of release by that organization. Even successful setup today cannot exclude future enrollment. Keep written return terms.

## 8. Get a buying analysis

On your own computer, unzip the report. Open **report.html** in a browser or **summary.txt** in a text editor. Inspect the contents for sensitive information. With the owner’s permission, attach **report.json** and **ai-analysis-prompt.md** to a web-enabled AI you trust, or paste the prompt and attach the JSON. Never upload a private report. Ask it to cite completed local sales and current repair quotes. If it cannot find sufficiently close comparisons, treat its pricing as uncertain.

## Basic Terminal fallback

If you specifically prefer a shell inspection and the owner permits it, download [maccheck-cli.sh](https://github.com/maximally0/Maccheck/releases/latest/download/maccheck-cli.sh). Use the same checksum procedure with this filename and inspect the script first. Never pipe a website into a command interpreter. Stop if the Mac’s security policy prevents this use.

In Terminal, with the script in Downloads, run the following. Replace `MYDRIVE` with the name of your connected drive exactly as it appears in Finder. The quotes handle spaces.

```sh
/bin/bash "$HOME/Downloads/maccheck-cli.sh" "/Volumes/MYDRIVE"
```

The script prints a summary and saves a **MacCheck-CLI-…zip**. Press Control-C to interrupt it. It has no interactive tests, benchmarks, saved ownership checks or native-app import. Do not use `sudo`.

[What is collected](../PRIVACY.md) · [What the tests mean](methodology.md) · [Report a problem](../CONTRIBUTING.md)
