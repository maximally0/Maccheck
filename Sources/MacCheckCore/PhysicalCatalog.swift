import Foundation

public enum ManualSection: String, Codable, CaseIterable {
    case physical, ownership, appleDiagnostics
}

public enum ManualGroup: String, CaseIterable {
    case body, display, keyboard, trackpad, media, ports
    case documents, release, setup

    public var section: ManualSection {
        switch self {
        case .documents, .release, .setup: return .ownership
        default: return .physical
        }
    }

    public var title: String {
        switch self {
        case .body: return "Body"
        case .display: return "Display"
        case .keyboard: return "Keyboard"
        case .trackpad: return "Trackpad"
        case .media: return "Sound & video"
        case .ports: return "Connections"
        case .documents: return "Proof of purchase"
        case .release: return "Account removal"
        case .setup: return "Reset & activation"
        }
    }
}

public struct ManualItem: Identifiable {
    public let id: String
    public let group: ManualGroup
    public let area: Area
    public let title: String
    public let instructions: String
    public let required: Bool
    public let critical: Bool
    public var section: ManualSection { group.section }

    fileprivate init(
        _ id: String, _ group: ManualGroup, _ area: Area,
        _ title: String, _ instructions: String,
        required: Bool = false, critical: Bool = false
    ) {
        self.id = id
        self.group = group
        self.area = area
        self.title = title
        self.instructions = instructions
        self.required = required
        self.critical = critical
    }
}

public enum ManualCatalog {
    // IDs are stable across versions so reports can distinguish a skipped check from a new one.
    public static let items: [ManualItem] = [
        .init("swelling", .body, .physical, "No sign of swelling",
              "Before using power, look across the bottom and palm rest for bulges, gaps or a lifted trackpad. If swollen, stop using or charging it and seek service. Never press it flat.", critical: true),
        .init("wet", .body, .physical, "Dry and safe to power",
              "Check for moisture, a burnt smell, scorch marks or excessive heat. Stop immediately and seek service if present. Keep liquid away from all ports.", critical: true),
        .init("liquid", .body, .physical, "No visible liquid damage",
              "With the Mac off, inspect around keys, vents and ports for sticky residue or corrosion. Ask about spills. Only a qualified technician can assess the inside."),
        .init("chassis", .body, .physical, "Case and corners",
              "Rotate the closed Mac under a light. Look for dents, scratches, twisted edges and missing feet. Check for rocking on a flat table."),
        .init("screws", .body, .physical, "Screws and seams",
              "Look for missing or stripped screws, pry marks and uneven gaps. Leave the Mac closed. Ask about earlier repairs."),
        .init("hinge", .body, .physical, "Hinge and lid alignment",
              "Open slowly to several angles. Check that it holds position, stays centered and closes flush without scraping. Stop if you feel resistance."),
        .init("repairs", .body, .physical, "Repair history matches the claim",
              "Compare repair receipts with visible wear and the seller’s account. On Apple silicon with macOS Tahoe 26 or later, check System Settings → General → About → Parts & Service when present. Note Used, Unknown, Unverified or Finish Repair. A missing section cannot rule out repairs."),
        .init("adapter", .body, .physical, "Power adapter markings",
              "Compare the plug, brand, model and printed output with the advertised adapter and Apple’s specification. Mismatched text is a clue. Wattage alone cannot authenticate it."),
        .init("cable", .body, .physical, "Cable and connector condition",
              "Look for split insulation, bent pins, discoloration and loose plugs. Never connect a damaged cable. Ask for a known-good replacement."),
        .init("sleep", .body, .reliability, "Sleep and wake",
              "Stop active tests and unplug external displays. Ask the seller to choose Apple menu → Sleep, wait, then press a key. Check for a prompt return without a restart."),
        .init("lid", .body, .reliability, "Lid sensor",
              "Without a dock or external screen, gently close the lid and wait a few seconds. Open it and check for a normal wake. Ask the seller to unlock it privately."),

        .init("glass", .display, .display, "Panel intact",
              "Look for cracked glass, a loose panel, severe pressure marks or exposed edges. Stop if there is sharp glass or a risk of further damage.", critical: true),
        .init("bezel", .display, .display, "Coating and bezel fit",
              "At an angle with the screen dark, look for coating wear, fingerprints under glass, uneven bezels or adhesive. Ask for receipts if the panel may have been changed."),
        .init("pixels", .display, .display, "No dead or stuck pixels",
              "Scan the full panel on white and black, then on red, green and blue. A dot that remains dark, bright or the wrong color may be a pixel defect."),
        .init("backlight", .display, .display, "Black level and light leaks",
              "In a dim area, inspect the black screen from straight ahead at normal brightness. Look for bright corners or patches. Local dimming can cause halos."),
        .init("uniformity", .display, .display, "Color and brightness uniformity",
              "Inspect white, gray and the gradient for tinted patches, stripes, shadows, retained images and uneven brightness."),
        .init("brightness", .display, .display, "Brightness controls",
              "Use the brightness keys or Control Center → Display. Move from dim to bright in steps. Return the brightness to its original setting."),
        .init("flicker", .display, .display, "No flicker or dropouts",
              "Check at several brightness settings and lid angles. Look for flicker, horizontal lines or intermittent loss of picture. Stop if uncomfortable."),
        .init("motion", .display, .display, "Moving image and graphics",
              "Watch the moving shapes. Look for corruption, unexpected blocks, tearing or blackouts. Occasional stutter can come from other apps. Repeat at idle before drawing conclusions."),
        .init("true-tone", .display, .display, "True Tone when supported",
              "Check System Settings → Displays for True Tone on the built-in screen. Ask before toggling and restore the setting. Its absence alone does not establish a replacement."),

        .init("keys", .keyboard, .peripherals, "Every letter, number and symbol",
              "Click the keyboard diagram and tap every key once. Watch for missing highlights and test sticky or loose keys again. Avoid entering anything private."),
        .init("modifiers", .keyboard, .peripherals, "Modifier and navigation keys",
              "Tap both Shift, Command and Option keys separately, then Control, Caps Lock, arrows, Tab, Delete, Return and Space. Restore Caps Lock when done."),
        .init("functions", .keyboard, .peripherals, "Function row or Touch Bar",
              "Try F1 through F12, using Fn or the globe key if needed. Confirm brightness and sound controls work. On Touch Bar models, check touch response across the strip."),
        .init("illumination", .keyboard, .peripherals, "Keyboard backlight",
              "On supported models, use Keyboard Brightness in Control Center or Keyboard settings in a dimmer area. Check each row and restore the original level."),
        .init("touch-id", .keyboard, .peripherals, "Touch ID demonstration",
              "If set up, ask the seller to lock and unlock with their own finger after signing in. Never add a fingerprint. A password can be required after a restart."),

        .init("click", .trackpad, .peripherals, "Primary and secondary clicks",
              "Click lightly in the test area using one finger and then two. The secondary click depends on the seller’s Trackpad settings."),
        .init("drag", .trackpad, .peripherals, "Tracking and dragging",
              "Click and draw slow diagonals and circles in the pad. Test the edges of the physical trackpad. Look for sudden jumps or unintended releases."),
        .init("gestures", .trackpad, .peripherals, "Multi-touch gestures",
              "With two fingers, scroll vertically and horizontally, pinch, then rotate. Check System Settings → Trackpad if a gesture is disabled."),
        .init("haptics", .trackpad, .peripherals, "Click feel and haptic feedback",
              "On supported models, feel for a consistent click near the center and corners. Check for loose movement or unusual rattling. Use light pressure."),
        .init("force", .trackpad, .peripherals, "Force Touch when supported",
              "If Force Click is enabled, press slightly deeper in the test area for a second click. Never push hard. A disabled setting or mechanical trackpad can prevent this event."),

        .init("left", .media, .peripherals, "Left speaker",
              "Disconnect headphones and Bluetooth audio. Select MacBook speakers in System Settings → Sound. Start at low volume and play the left test. Listen for sound on the left."),
        .init("right", .media, .peripherals, "Right speaker",
              "Play the right test. Compare loudness and clarity. Check system audio balance and mono audio settings if both tests sound centered."),
        .init("distortion", .media, .peripherals, "Clarity and distortion",
              "Listen for rattling, crackle or dropouts on each side at a comfortable volume. Do not test at maximum volume."),
        .init("mic", .media, .peripherals, "Microphone input",
              "With permission, start the level meter and speak quietly. Confirm the meter changes with your voice and falls when silent. This cannot certify recording quality."),
        .init("camera", .media, .peripherals, "Built-in camera",
              "Ask everyone in view before starting the preview. Check focus, exposure, color and smooth motion. Cover the Mac’s camera briefly to confirm the correct source."),
        .init("jack", .media, .peripherals, "Headphone jack",
              "At low volume, connect known-good wired headphones. Replay each side, check for crackle and confirm the speakers resume after unplugging."),

        .init("wifi", .ports, .peripherals, "Wi-Fi link and transfer",
              "With permission, join a trusted hotspot. Check link stability and compare a transfer using your own test data with a known-good device nearby. Link speed alone cannot predict internet speed."),
        .init("bluetooth", .ports, .peripherals, "Bluetooth",
              "Ask permission to pair your own mouse or headphones. Use them for a minute, disconnect, then remove only your test accessory."),
        .init("usb", .ports, .peripherals, "USB data on every port",
              "Use a trusted accessory and known-good data cable. Test each port, including both plug orientations for USB-C. Confirm detection in System Information → USB. Note the exact port if a test fails."),
        .init("usb-power", .ports, .peripherals, "USB-C charging",
              "Try a compatible charger on each port that supports charging. Check the battery menu for a change in power source. Charging can pause on a full or optimized battery."),
        .init("thunderbolt", .ports, .peripherals, "Thunderbolt",
              "On supported ports, attach a known-good Thunderbolt device with a certified cable and check System Information → Thunderbolt/USB4. A basic USB accessory tests only USB."),
        .init("magsafe", .ports, .peripherals, "MagSafe",
              "If fitted, check for debris or damage before attaching the correct charger. Look for a stable indicator and confirm external power in the battery menu."),
        .init("external", .ports, .peripherals, "External display",
              "Connect a known-good display and compatible cable, then check System Settings → Displays. Confirm a stable picture at a supported resolution and refresh rate."),
        .init("hdmi", .ports, .peripherals, "HDMI",
              "If fitted, use a trusted HDMI cable and monitor. Verify picture and audio when supported. Restore the built-in speakers afterwards."),
        .init("sd", .ports, .peripherals, "SD card reader",
              "If fitted, insert your own write-locked, non-sensitive test card. Check that Finder detects the card and eject it safely before removal. Never browse the seller’s files."),

        .init("seller", .documents, .security, "Seller has the right to sell",
              "Confirm the seller’s identity and authority to transfer this specific Mac. Request a signed sale receipt and terms for a refund if a lock appears. Keep personal details outside this report.",
              required: true, critical: true),
        .init("invoice", .documents, .security, "Original invoice or traceable purchase record",
              "Ask for the original invoice. Match the device and buyer to the seller or verify a documented chain of sale. Mark inconclusive if you cannot establish how they acquired it.",
              required: true, critical: true),
        .init("serial", .documents, .security, "Serial numbers match",
              "Compare Apple menu → About This Mac with the underside, invoice, original box if available and seller’s claim. Resolve any difference with documented repairs. Do not copy serials into notes.",
              required: true, critical: true),
        .init("coverage", .documents, .security, "Apple coverage matches the claim",
              "On your own device, enter the serial privately at checkcoverage.apple.com. Match the product and coverage dates. Confirm any AppleCare transfer. An expired warranty is fine if accurately disclosed. Coverage cannot prove ownership."),
        .init("release", .documents, .security, "No unresolved organizational claim",
              "For ex-company or school equipment, verify release from Apple Business or School Manager with the organization. Local profile removal is insufficient. For private sales, confirm private purchase records and no conflicting management evidence.",
              required: true, critical: true),

        .init("profiles", .release, .security, "Management profiles reviewed",
              "Ask the seller to show System Settings → General → Device Management, or search for Profiles. Investigate any organization, unfamiliar certificate or required enrollment. Do not remove profiles yourself.",
              required: true, critical: true),
        .init("recovery", .release, .security, "Startup and recovery accessible",
              "After exporting, have the seller demonstrate Recovery. On Apple silicon, hold power at startup and choose Options → Continue. On Intel, hold Command-R at startup. Owner authentication can be normal. Stop at unexplained firmware or Recovery locks. Change no settings.",
              required: true, critical: true),
        .init("find-my", .release, .security, "Seller turned off Find My Mac",
              "Ask the seller to open System Settings → their name → iCloud → See All → Find My Mac and turn it off, or demonstrate removal from Find My. Only the seller should enter credentials.",
              required: true, critical: true),
        .init("account", .release, .security, "Seller’s Apple Account removed",
              "Witness sign-out in System Settings or the seller’s official Erase Assistant flow. Confirm the old account is disconnected. Never request passwords or sign in yourself before transfer.",
              required: true, critical: true),

        .init("reset", .setup, .security, "Witnessed a seller-authorized factory reset",
              "Export your report off the Mac first. The owner must back up their data and perform Apple’s official erase process themselves. On supported Macs they can use General → Transfer or Reset. Verify that Setup Assistant starts from scratch.",
              required: true, critical: true),
        .init("activation", .setup, .security, "Activated online without a previous owner",
              "Witness activation during setup on a trusted, unrestricted internet connection. Stop if a previous owner’s Apple Account is required, the device is locked or activation cannot finish. An optional sign-in page is different from Activation Lock.",
              required: true, critical: true),
        .init("remote-management", .setup, .security, "No Remote Management during online setup",
              "Stay online through Setup Assistant to the desktop. Stop at any Remote Management, organizational sign-in, mandatory enrollment or deferred enrollment notice. Verify Device Management again. A clear setup cannot rule out a future assignment.",
              required: true, critical: true)
    ]
}
