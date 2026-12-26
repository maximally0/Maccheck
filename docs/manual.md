# In-store guide to hands-on checks

Plan to make two passes. Inspect the running Mac with the seller, then witness the handover before you pay. A fresh desktop on a Mac that was already set up tells you very little about ownership.

**Stop immediately** for a bulging battery, a lifted trackpad, moisture, severe heat, a burning smell or damaged power equipment. Avoid pressure, disassembly and charging. Ask the seller to make the equipment safe and seek professional service. A suspect Mac is no place for a stress test.

[Download the printable shop checklist](shop-card.pdf?raw=true) for a short, fillable version.

## Before you start

- Ask permission to use the Mac, run tests, connect accessories and export results. Have the seller save their work. They should handle their passwords, account and any reset themselves.
- Bring a trusted USB drive, a data-capable cable and any accessories you care about. A phone with a working hotspot can help with activation. Bring wired headphones, a Bluetooth mouse and a monitor cable if those features matter.
- Check the case, screws, edges, keyboard and charging ports in good light. Compare the printed serial privately with **Apple menu → About This Mac**, the invoice and any box. **Apple menu** means the  in the upper-left corner. **Command** is the ⌘ key beside the space bar.
- Consider running [Apple Diagnostics](#run-apple-diagnostics-at-startup) before collecting the rest of the report. It requires a restart. Save any work before leaving macOS.

## Record what you actually observe

Open **Hands-on tests** in the sidebar and select a group. At the right of each row, choose **Passed**, **Failed**, **Skipped** or **Inconclusive**. You can also click the empty circle at left to record a pass. Leave untouched items **Untested**. The report calls a manual pass **Manually verified**. A highlighted key, a displayed camera preview and a successful benchmark never mark a physical check as passed for you. Wait for intensive scans to finish before changing the power source or using interactive tools.

Use the pencil button for brief notes such as “left rear port charges but USB data failed with two cables.” Avoid names, serials and contact details. Notes are omitted from exported reports by default. If you choose to include them, review the contents yourself before sharing.

| Group | How to test | How to read it |
| --- | --- | --- |
| Body | Check the Mac on a flat surface. Open the lid slowly, check the hinge and compare repair receipts. After saving work and stopping tests, have the seller demonstrate sleep and waking by opening the lid. | Ask about scratches, bent corners, stripped screws and uneven gaps. Cosmetic wear alone cannot identify the cause. |
| Display | Click a swatch to fill the screen. Click again or use the arrow keys to cycle. Escape or right-click closes the test. Inspect white, black, red, green, blue, gray and a gradient. Start the separate 30-second moving pattern only if comfortable. | Look for a dot that stays bright, dark or the wrong color, uneven tint, faint images, lines and blackouts. Check different brightness levels and viewing angles. Local dimming can produce halos. A missed frame alone cannot diagnose a GPU. |
| Keyboard | Choose [ANSI, ISO or JIS](https://support.apple.com/en-us/102743) from the layout menu. Click **Test keys** and tap one key at a time. Hold Fn or the globe key to try F1–F12, including on a Touch Bar. Press Escape to stop. Have the seller demonstrate Touch ID with their own fingerprint. | The diagram uses approximate physical positions and reference labels. Regional legends and remappings can differ. macOS may reserve function, language and power keys. Confirm unusual keys separately. Avoid typing shortcuts or anything private. |
| Trackpad | Drag slow diagonals, try primary and secondary clicks, scroll in two directions, pinch and rotate over the pad. If supported, try a gentle deeper click. | A line shows your last drag. A check confirms delivery of a gesture to the app. Settings and hardware can disable gestures. Judge jumps, click feel and vibration yourself. |
| Sound & video | Select built-in output and input in **System Settings → Sound**. Begin at low volume. Try one channel at a time, then repeat with wired headphones. With permission, start the mic meter and camera separately. | Mono audio, balance, external microphones or an occupied camera can alter the result. Confirm the selected input and listen for crackle. The meter indicates changes in input level. It cannot assess speech quality. |
| Connections | Try a known-good accessory on every applicable port. Check USB data and charging separately. Use a certified Thunderbolt cable and Thunderbolt device for that test. Try MagSafe, HDMI, a monitor and your own test SD card where available. | Consult the exact model’s [technical specifications](https://support.apple.com/specs). Skip absent features. Confirm a suspected fault with a second cable or accessory. |
| Wireless | Ask to use a trusted hotspot, check link stability, then pair a test accessory with permission. Remove only your test pairing when finished. | A negotiated link rate differs from real transfer speed. Distance, the access point, interference and the internet connection all affect results. |

The keyboard responds only while its own map has focus. It tracks a temporary set of physical key codes. It never reads text, records key order or exports the map. Pressing **Clear** resets the highlights. Speaker tests synthesize a one-second sweep in one channel. The mic meter uses live level data and the camera uses a local preview. Neither saves media. Click **Stop** to end the test. Capture also stops when you leave the group, switch apps or reach 20 seconds. macOS remembers camera and microphone permissions under **System Settings → Privacy & Security**. Respect the seller’s choice to decline. If using another app to demonstrate a feature, keep personal files and previous recordings out of view.

## Evaluate service history

On Apple silicon running macOS Tahoe 26 or later, open **System Settings → General → About** and look for **Parts & Service**. Apple shows this section only for detected qualifying repairs. Which components qualify depends on the model. Only the latest service for a component may appear.

- **Genuine** indicates an Apple-verified repair using genuine parts and processes.
- **Used** indicates a part previously installed in another Mac.
- **Unknown** can indicate a modified, malfunctioning, unverified or non-genuine part.
- **Unverified** can indicate a replacement logic board whose status may affect features such as Apple Pay.
- **Finish Repair** indicates an incomplete calibration process. Ask the seller to resolve it with Apple before purchase. A part can be linked to someone else’s account.

Compare the history with receipts and the seller’s claims. A missing entry, a low battery cycle count, a missing True Tone control or a changed serial alone cannot establish the repair history. See Apple’s [parts and service history](https://support.apple.com/en-us/123123) and [Repair Assistant](https://support.apple.com/en-us/123128).

## Run Apple Diagnostics at startup

Apple Diagnostics is a separate startup environment. MacCheck cannot run it inside macOS. It may require a network connection. Ask the owner before restarting. If you already collected results, **save the exported ZIP on your own drive** and eject the drive before shutting down.

1. Place the Mac on a stable, ventilated surface. Connect safe AC power. Remove accessories other than a required keyboard, mouse, display or Ethernet connection. Have the seller choose **Apple menu → Shut Down**.
2. On **Apple silicon**, keep holding the power or Touch ID button until startup options appear. Release it. Hold **Command-D** until restart.
3. On **Intel**, turn on the Mac and immediately hold **D**. Release it at a progress bar or language prompt. If needed, retry with **Option-D** over the internet.
4. Follow Apple’s prompts. If offered, choose **Run Offline** unless Apple has arranged a support session. In macOS Tahoe 26 or later, choose each relevant test, including display, keyboard and trackpad where offered. Older versions select tests automatically.
5. Write down the codes and which tests produced them. If the Mac reports **PPT005**, shut it down and discontinue use. Seek service for the incorrectly installed battery. Otherwise restart normally. Open MacCheck, reopen your own saved report if necessary, choose **Apple Diagnostics** and type the codes separated by spaces or commas. Export again.

The offline decoder recognizes the 128 specific codes in Apple’s [reference code table](https://support.apple.com/en-us/102334), published December 15, 2025. It matches exact identifiers and leaves unknown codes inconclusive. Entered codes are buyer observations. A code such as **ADP000** describes only the selected test. A connection warning or a low charge may call for a retest. For current instructions, use [Apple’s startup guide](https://support.apple.com/en-us/102550). Give any unresolved reference code to Apple or an authorized service provider.

## Witness the transfer before paying

Keep the seller’s personal documents, account details and credentials out of MacCheck. Open **Ownership** in the sidebar to record these steps manually.

1. **Establish authority to sell.** Check the original invoice and chain of ownership. Obtain a sale receipt with the serial and written refund terms for lock or management problems. Keep those records separately. Check [Apple coverage](https://checkcoverage.apple.com/) privately on your own device. Confirm any [AppleCare transfer](https://support.apple.com/en-us/111801).
2. **Investigate management.** Have the owner show Device Management or Profiles in System Settings. For an ex-company or school Mac, confirm formal release from the organization with its authorized administrator. Simply removing local management software cannot release a server-side assignment.
3. **Check Recovery.** Save first. On Apple silicon, hold the power button at startup and use **Options → Continue**. On Intel, start with **Command-R**. The owner may need to authenticate. Leave settings unchanged. Stop at unexplained firmware or recovery restrictions. See [Apple’s startup keys](https://support.apple.com/en-us/102603).
4. **Have the seller remove Find My and their Apple Account.** Only the owner should enter credentials. Verify [Activation Lock](https://support.apple.com/en-us/102541) is resolved. Do not accept a promise to fix it later.
5. **Preserve the evidence.** Export to your own drive again. Check the ZIP opens and contains the report. Eject the drive. Any reset will delete the local app and reports.
6. **Witness the owner’s factory reset.** The owner must back up their data and perform the appropriate [official Apple transfer process](https://support.apple.com/en-us/102773) themselves. Supported Apple silicon and T2-equipped Macs can use [Erase All Content and Settings](https://support.apple.com/en-us/102664). MacCheck does not erase the Mac.
7. **Stay online through setup.** Use a trusted, unrestricted network. Watch for Activation Lock, Remote Management, a required organization login or a deferred enrollment prompt. Stop at any such screen. An optional invitation to sign in differs from a demand for a previous owner’s credentials. Agree on how to reach the desktop with the seller before starting. Avoid entering your own Apple Account until the transfer is settled.
8. **Recheck the fresh Mac.** Check Device Management again. Launch MacCheck from your trusted copy. In Finder, double-click your saved ZIP to unpack it. In MacCheck choose **Reopen report…** or press **Command-O**, then choose the extracted `report.json`. Confirm the device matches, update the checks you actually witnessed and export a new ZIP. A reopened file can be edited and its original observations may describe another device.

Apple documents cases where management enrollment can appear later, including a deferred setup experience on macOS 14 and later. [Read Apple’s Automated Device Enrollment guide](https://support.apple.com/guide/deployment/automated-device-enrollment-management-dep73069dd57/web). Even an apparently clean online setup cannot prove legal ownership or rule out a future enrollment. If the seller refuses a required step or you cannot resolve a discrepancy, keep your money.

## What the tests cover

For contributors, `swift test --filter PhysicalTests` checks the offline code table, ownership gates, malformed input, saved-report round trips, keyboard maps, channel isolation and level calculations. On macOS the suite also checks key codes against Apple’s HIToolbox constants. The keyboard smoke check in the CI build feeds locally constructed events directly to the app’s focused responder. It has no global keyboard monitor and cannot establish that the physical keyboard works.

The app requests [capture permission](https://developer.apple.com/documentation/avfoundation/avcapturedevice/requestaccess(for:completionhandler:)) separately for each input. The mic test reduces short PCM buffers to a relative level, using channel power metadata when necessary. An unsupported input path can leave the meter unavailable. No microphone or camera test is started by a scan or automated build.

Physical validation still requires the corresponding MacBook. Test in both light and dark mode. Confirm Escape exits the panel test, key highlights stop after focus changes, enabled gestures register, camera and microphone indicators stop promptly, and a denied permission leaves other checks usable. Inspect an exported report for sensitive data before sharing. Report only model, operating-system version, steps and relevant redacted results in a bug report.
