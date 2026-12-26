import SwiftUI
import MacCheckCore

/// A user records every outcome explicitly. A received key, a speaker sweep or
/// even a visible preview is never promoted to a passed inspection.
struct PhysicalView: View {
    @Binding var responses: [String: ManualResponse]
    @Binding var codes: String
    let appleSilicon: Bool
    let section: ManualSection
    var active: Check? = nil

    @State private var physicalGroup = ManualGroup.body
    @State private var ownershipGroup = ManualGroup.documents

    private var isOwnership: Bool { section == .ownership }
    private var selected: Binding<ManualGroup> { isOwnership ? $ownershipGroup : $physicalGroup }
    private var group: ManualGroup { selected.wrappedValue }
    private var groups: [ManualGroup] { ManualGroup.allCases.filter { $0.section == section } }
    private var rows: [ManualItem] { ManualCatalog.items.filter { $0.group == group } }
    private var unsafe: Bool { ManualCatalog.unsafeToRun(responses: responses, codes: codes) }

    var body: some View {
        if section == .appleDiagnostics {
            AppleTestGuide(codes: $codes, appleSilicon: appleSilicon, unsafe: unsafe, running: active != nil)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .frame(maxWidth: 830, alignment: .leading)
                    .padding(.horizontal, 32)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                    .padding(.bottom, 16)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        guidance
                            .padding(.vertical, 18)
                        ForEach(rows) { item in
                            Divider()
                            ManualCheckRow(item: item, response: binding(for: item))
                                .padding(.vertical, 15)
                        }
                        pageFooter
                            .padding(.top, 14)
                    }
                    .frame(maxWidth: 830, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity)
                }
                .id(group)
            }
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: PhysicalCaptureSupport.showKeyboardRequest)) { _ in
                if section == .physical { physicalGroup = .keyboard }
            }
            #endif
        }
    }

    private var header: some View {
        let counted = ManualCatalog.items.filter { $0.section == section && (!isOwnership || $0.required) }
        let complete = counted.filter { item in
            let status = responses[item.id]?.status ?? .untested
            return isOwnership ? status == .passed : status == .passed || status == .failed
        }.count
        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .firstTextBaseline) {
                Text(isOwnership ? "Ownership & transfer" : "Hands-on inspection")
                    .font(.largeTitle.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                ProgressView(value: Double(complete), total: Double(max(1, counted.count)))
                    .frame(width: 74)
                    .accessibilityHidden(true)
                Text("\(complete) of \(counted.count) \(isOwnership ? "required checks verified" : "checked")")
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Text(isOwnership ?
                 "Keep payment on hold until you witness each required step. No local scan can prove ownership or rule out future enrollment." :
                 "Click a circle to pass a check you tried. Use the menu for a failure, a skipped feature or an inconclusive result.")
                .font(.system(size: 14)).lineSpacing(2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Picker("Inspection group", selection: selected) {
                ForEach(groups, id: \.self) { item in
                    Text(item.title).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder
    private var guidance: some View {
        if unsafe {
            BuyerNotice(title: "Stop using this Mac",
                        bodyText: "Shut it down safely. Do not charge or continue testing a potentially unsafe Mac. Arrange professional service.",
                        symbol: "exclamationmark.triangle.fill", color: .red)
        } else if let active, active.isWorkload || active == .filesystem {
            BuyerNotice(title: "\(active.title) in progress",
                        bodyText: active == .discharge
                        ? "Keep the Mac idle and unplugged. Leave the screen brightness steady until the test ends. Interactive tools resume afterward."
                        : "You can record earlier observations. Wait for the scan to finish before changing power, closing the lid, resetting the Mac or using interactive tools.",
                        symbol: "clock")
        } else {
            switch group {
            case .body:
                VStack(alignment: .leading, spacing: 12) {
                    BuyerNotice(title: "Check for damage before applying power",
                                bodyText: "Inspect the battery area and ports first. Keep the Mac on a dry, stable, well-ventilated surface.",
                                symbol: "exclamationmark.shield", color: .orange)
                    AppleWebLink("Apple’s parts and service history guide", "https://support.apple.com/en-us/123123")
                }
            case .display:
                PhysicalDisplayTool()
            case .keyboard:
                PhysicalKeyboardTool()
            case .trackpad:
                PhysicalTrackpadTool()
            case .media:
                PhysicalMediaTool()
            case .ports:
                VStack(alignment: .leading, spacing: 12) {
                    BuyerNotice(title: "Use your own trusted accessories",
                                bodyText: "Check which ports this model supports. Test one at a time. Never use the seller’s personal files as test data.",
                                symbol: "cable.connector")
                    AppleWebLink("Look up Apple’s technical specifications", "https://support.apple.com/specs")
                }
            case .documents:
                VStack(alignment: .leading, spacing: 12) {
                    BuyerNotice(title: "Check the paperwork yourself",
                                bodyText: "Use Apple’s site on a trusted device. MacCheck never submits the serial number. An organization must formally release any former fleet device.",
                                symbol: "doc.text.magnifyingglass")
                    AppleWebLink("Check coverage with Apple", "https://checkcoverage.apple.com/")
                }
            case .release:
                VStack(alignment: .leading, spacing: 12) {
                    BuyerNotice(title: "Keep accounts private",
                                bodyText: "Only the seller should remove their account. Give them privacy when they enter passwords. Export before any restart. Never bypass a lock.",
                                symbol: "lock.shield")
                    AppleWebLink("Apple’s Activation Lock guide", "https://support.apple.com/en-us/102541")
                }
            case .setup:
                VStack(alignment: .leading, spacing: 12) {
                    BuyerNotice(title: "Export to your own drive before the seller resets the Mac",
                                bodyText: "A reset deletes the app and local reports. Only the owner should erase the Mac after backing up. After setup, reopen report.json from your saved ZIP to record what you witnessed. MacCheck cannot observe Setup Assistant.",
                                symbol: "externaldrive", color: .orange)
                    AppleWebLink("Apple’s official transfer instructions", "https://support.apple.com/en-us/102773")
                }
            }
        }
    }

    private func binding(for item: ManualItem) -> Binding<ManualResponse> {
        Binding(get: { responses[item.id] ?? ManualResponse() },
                set: { responses[item.id] = $0 })
    }

    @ViewBuilder
    private var pageFooter: some View {
        if let index = groups.firstIndex(of: group), index + 1 < groups.count {
            let next = groups[index + 1]
            HStack {
                Spacer()
                Button {
                    selected.wrappedValue = next
                } label: {
                    Label("Next · \(next.title)", systemImage: "arrow.right")
                }
                .controlSize(.large)
            }
        } else {
            Text(isOwnership ?
                 "If ownership, activation or enrollment remains unclear, leave payment on hold." :
                 "Return to any group to update a result. Review outstanding checks in the report before paying.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct BuyerNotice: View {
    let title: String
    let bodyText: String
    let symbol: String
    var color = Color.inspection

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundColor(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(bodyText)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct AppleWebLink: View {
    let title: String
    let destination: String

    init(_ title: String, _ destination: String) {
        self.title = title
        self.destination = destination
    }

    var body: some View {
        if let url = URL(string: destination) {
            Link(destination: url) {
                Label(title, systemImage: "arrow.up.right.square")
                    .foregroundColor(.inspection)
            }
            .help("Open \(url.host ?? "Apple") in your browser. Internet access required.")
        }
    }
}

private struct ManualCheckRow: View {
    let item: ManualItem
    @Binding var response: ManualResponse
    @State private var editing = false
    private let choices: [Status] = [.untested, .passed, .failed, .skipped, .inconclusive]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                if response.status == .untested || response.status == .passed {
                    Button {
                        response.status = response.status == .untested ? .passed : .untested
                    } label: {
                        symbol.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(response.status == .passed ? "Undo manual pass" : "Mark this check as manually passed")
                    .accessibilityLabel(response.status == .passed ? "Undo pass for \(item.title)" : "Mark \(item.title) passed")
                } else {
                    symbol.accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(item.title).font(.headline)
                        if item.required {
                            Text("Required").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                    Text(item.instructions)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if item.critical && response.status == .failed {
                        Text("Resolve this issue before paying.")
                            .foregroundColor(.red)
                            .font(.callout.weight(.medium))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Picker("Result for \(item.title)", selection: $response.status) {
                    ForEach(choices, id: \.self) { status in
                        Text(status.title).tag(status)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 125)
                .accessibilityLabel("Result for \(item.title)")
                Button { editing.toggle() } label: {
                    Image(systemName: response.notes.isEmpty ? "square.and.pencil" : "note.text")
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(editing ? "Close note" : "Add or edit note")
                .accessibilityLabel("Notes for \(item.title)")
            }
            if editing {
                TextField("Optional note · avoid identifiers and personal details",
                          text: Binding(get: { response.notes }, set: { response.notes = String($0.prefix(1024)) }),
                          axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .padding(.leading, 32)
                Text("Notes are omitted from the ZIP unless you choose to include them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 32)
            }
        }
    }

    private var symbol: some View {
        Image(systemName: response.status.manualIcon)
            .foregroundColor(response.status.manualColor)
            .font(.system(size: 16, weight: .medium))
            .frame(width: 20, height: 22)
    }
}

private extension Status {
    var manualIcon: String {
        switch self {
        case .passed, .manual: return "checkmark.circle.fill"
        case .failed: return "xmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .skipped: return "minus.circle"
        case .inconclusive: return "questionmark.circle"
        default: return "circle"
        }
    }

    var manualColor: Color {
        switch self {
        case .passed, .manual: return .green
        case .failed: return .red
        case .warning, .inconclusive: return .orange
        default: return .secondary
        }
    }
}

private struct AppleTestGuide: View {
    @Binding var codes: String
    let appleSilicon: Bool
    let unsafe: Bool
    let running: Bool
    @State private var chosenPlatform: Bool?

    private var silicon: Bool { chosenPlatform ?? appleSilicon }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Apple Diagnostics")
                    .font(.largeTitle.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if unsafe {
                    BuyerNotice(title: "Stop using this Mac",
                                bodyText: "Do not charge, restart or continue testing. Shut down safely and arrange professional service.",
                                symbol: "exclamationmark.triangle.fill", color: .red)
                } else if running {
                    BuyerNotice(title: "A MacCheck scan is running",
                                bodyText: "Finish or cancel it, then export your report before restarting for Apple Diagnostics.",
                                symbol: "clock")
                } else {
                    Text("Apple’s hardware tests run at startup, outside MacCheck. Run them first if possible. Otherwise, export the report before shutting down and reopen its report.json after restarting.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Picker("Startup instructions", selection: Binding(get: { silicon }, set: { chosenPlatform = $0 })) {
                        Text("Apple silicon").tag(true)
                        Text("Intel").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 320)
                    guide
                }
                Divider()
                entry
                Divider()
                HStack(spacing: 20) {
                    AppleWebLink("Apple’s startup instructions", ManualCatalog.appleStartURL)
                    AppleWebLink("Official reference codes", ManualCatalog.appleCodeURL)
                }
            }
            .frame(maxWidth: 830, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 16) {
            step(1, "Prepare with the seller",
                 "Have the owner save their work and shut down from the Apple menu. Use a hard, ventilated surface and connect safe AC power. Disconnect accessories except essential display, keyboard, mouse and Ethernet if needed.")
            if silicon {
                step(2, "Hold power, then press ⌘ D",
                     "Keep holding the power or Touch ID button until Options appears. Release power. Hold Command and D together until the Mac restarts.")
            } else {
                step(2, "Hold D as you start up",
                     "Turn on the Mac and immediately hold D until a progress bar or language chooser appears. If needed, retry from shutdown with Option and D for internet diagnostics.")
            }
            step(3, "Follow Apple’s prompts",
                 "A network connection may be requested. Choose Run Offline if offered, unless Apple has arranged a support session. On macOS Tahoe 26 or later, choose each relevant test. Earlier versions select automatically.")
            step(4, "Write down the reference codes",
                 "Record the codes and which tests ran. Restart normally and reopen MacCheck. Type the codes below. A clean result cannot exclude every defect.")
        }
    }

    private func step(_ number: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Text("\(number)")
                .font(.callout.weight(.semibold))
                .frame(width: 25, height: 25)
                .background(Color.inspection.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Codes you witnessed").font(.title3.weight(.semibold))
            TextField("Separate reference codes with spaces or commas", text: Binding(
                get: { codes }, set: { value in
                    guard value.utf8.count > 512 else { codes = value; return }
                    // Do not silently turn the end of a pasted warning into a clean result.
                    let warning = ManualCatalog.unsafeToRun(responses: [:], codes: value) ? "PPT005 " : ""
                    codes = warning + String(decoding: value.utf8.prefix(498), as: UTF8.self) + " …"
                }))
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .controlSize(.large)
                .disableAutocorrection(true)
                .accessibilityLabel("Apple Diagnostics reference codes")
            Text("Recorded as a manual observation. Enter codes only, never a serial number or personal information.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(ManualCatalog.interpret(codes)) { result in
                BuyerNotice(title: "\(result.title) · \(result.value)",
                            bodyText: result.detail,
                            symbol: result.status.manualIcon, color: result.status.manualColor)
            }
        }
    }
}
