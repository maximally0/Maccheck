import SwiftUI
import MacCheckCore

extension Status {
    var color: Color {
        switch self {
        case .passed: return .inspection
        case .manual: return .blue
        case .warning: return .orange
        case .failed: return .red
        default: return .secondary
        }
    }
    var symbol: String {
        switch self {
        case .passed: return "checkmark.circle"
        case .failed: return "xmark.octagon"
        case .manual: return "hand.thumbsup"
        case .warning: return "exclamationmark.triangle"
        case .skipped: return "forward.end"
        case .unsupported: return "minus.circle"
        case .inconclusive: return "questionmark.circle"
        case .info: return "info.circle"
        case .untested: return "circle.dotted"
        }
    }
}

struct StatusLabel: View {
    let status: Status
    var body: some View {
        Label(status.title, systemImage: status.symbol)
            .font(.callout.weight(.medium))
            .foregroundStyle(status.color)
            .fixedSize()
    }
}

struct ResultsView: View {
    @ObservedObject var store: InspectionStore
    @State private var issuesOnly = false
    @State private var query = ""
    @State private var openAreas: Set<Area> = [.hardware, .security]
    @State private var reveal = false

    private var rows: [Finding] {
        store.session.findings(options: ExportOptions(includeIdentifiers: reveal)).filter { !$0.id.hasPrefix("manual.") }
    }
    private var matching: [Finding] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return rows.filter { item in
            (!issuesOnly || item.status.needsReview || item.critical) &&
            (text.isEmpty || [item.title, item.value, item.detail, item.area.title].contains { $0.localizedCaseInsensitiveContains(text) })
        }
    }

    var body: some View {
        let all = rows
        let visible = matching
        let grouped = Dictionary(grouping: visible, by: \.area)
        let issues = all.filter { $0.status.needsReview || $0.critical }
        ScrollingPage {
            if all.isEmpty {
                PageHeading(title: "Test results", description: store.isRunning ? "Waiting for the first check to finish." : "Run a scan to see measurements. You can also enter Apple Diagnostics codes after restarting.")
                Button(store.isRunning ? "Show progress" : "Choose a scan") {
                    store.navigate(.inspect)
                }.buttonStyle(.borderedProminent).controlSize(.large)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(store.session.phase.title).font(.largeTitle.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Review & export") { store.navigate(.report) }
                            .controlSize(.large).buttonStyle(.borderedProminent)
                    }
                    Text(summaryLine).font(.title3).textSelection(.enabled)
                    if let critical = issues.first(where: \.critical) {
                        NoticeStrip(text: "Do not pay yet. \(critical.title) · \(critical.value). \(critical.detail)",
                                    icon: "exclamationmark.octagon.fill", color: .red)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else {
                        Text("Keep payment on hold until you verify account removal and setup online. A scan cannot establish ownership.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button("Hands-on tests") { store.navigate(.physical) }
                        Button("Ownership checks") { store.navigate(.ownership) }
                        Button("Compare listing") { store.navigate(.listing) }
                        Spacer()
                        if all.contains(where: \.sensitive) {
                            Toggle("Show serials", isOn: $reveal).toggleStyle(.checkbox)
                                .help("Reveals identifiers on screen until you leave this page. Export settings are separate.")
                        }
                    }
                }
                HStack(spacing: 12) {
                    TextField("Find a test or measurement", text: $query)
                        .textFieldStyle(.roundedBorder).controlSize(.large)
                        .frame(maxWidth: 300)
                    Toggle("Issues only (\(issues.count))", isOn: $issuesOnly).toggleStyle(.checkbox)
                    Spacer()
                    Button(openAreas.isEmpty ? "Expand all" : "Collapse all") {
                        openAreas = openAreas.isEmpty ? Set(Area.allCases) : []
                    }
                    .disabled(!query.isEmpty || issuesOnly)
                }
                if visible.isEmpty {
                    Text(issuesOnly && query.isEmpty ? "No warnings or failures recorded. Review the untested and unavailable checks too." : "No matching results.")
                        .foregroundStyle(.secondary)
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Area.allCases) { area in
                        if let results = grouped[area] {
                            Divider()
                            DisclosureGroup(isExpanded: expanded(area)) {
                                VStack(spacing: 0) {
                                    ForEach(results) { finding in
                                        Divider()
                                        FindingRow(item: finding).padding(.vertical, 12)
                                    }
                                }.padding(.leading, 18)
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: area.symbol).foregroundStyle(Color.inspection).frame(width: 22)
                                    Text(area.title).font(.headline)
                                    Spacer()
                                    let flags = results.filter { $0.status.needsReview || $0.critical }.count
                                    if flags > 0 {
                                        Text("\(flags) to review").foregroundStyle(.orange)
                                    } else {
                                        Text("\(results.count) results").foregroundStyle(.secondary)
                                    }
                                }.padding(.vertical, 14)
                            }
                        }
                    }
                }
                Text("Observed values carry no pass or fail verdict. Missing sensor data and absent comparison groups are common. The report also includes your manual checklist.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .onDisappear { reveal = false }
    }

    private var summaryLine: String {
        if store.session.result("security.guest") != nil {
            return "Virtual machine · Inspect the physical Mac directly"
        }
        let parts = ["hardware.model", "hardware.chip", "hardware.memory", "storage.capacity"].compactMap { key in
            store.session.measurements.first { $0.id == key && !$0.sensitive && [.info, .passed, .warning].contains($0.status) }?.value
        }
        return parts.isEmpty ? "Configuration not yet established" : parts.joined(separator: "  ·  ")
    }

    private func expanded(_ area: Area) -> Binding<Bool> {
        Binding(get: { !query.isEmpty || issuesOnly || openAreas.contains(area) }, set: { value in
            if value { openAreas.insert(area) } else { openAreas.remove(area) }
        })
    }
}

private struct FindingRow: View {
    let item: Finding
    @State private var details = false
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 13) {
                Text(item.title).fontWeight(.medium)
                Spacer()
                StatusLabel(status: item.status)
                Button {
                    details.toggle()
                } label: {
                    Image(systemName: details ? "chevron.up.circle" : "chevron.down.circle").font(.title3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(details ? "Hide details for \(item.title)" : "Show details for \(item.title)")
            }
            Text(verbatim: item.value).font(.system(size: 16, weight: .medium))
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if item.samples.count > 1 {
                TrendLine(values: item.samples).frame(height: 50).padding(.vertical, 5)
            }
            if !item.detail.isEmpty && (item.status.needsReview || details || item.critical) {
                Text(verbatim: item.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if details {
                Text("\(item.source) · \(item.confidence.rawValue.capitalized) confidence")
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                if !item.samples.isEmpty {
                    Text("\(item.samples.count) readings in the report").font(.caption).foregroundStyle(.secondary)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
