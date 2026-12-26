import SwiftUI
import MacCheckCore

struct ReviewView: View {
    @ObservedObject var store: InspectionStore
    @State private var showScoring = false

    var body: some View {
        let review = store.session.assessment()
        ScrollingPage {
            HStack(alignment: .firstTextBaseline) {
                Text("Review & export").font(.largeTitle.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { store.exportSheet = true } label: {
                    Label(store.isRunning ? "Export partial report" : "Export ZIP", systemImage: "square.and.arrow.up")
                }.controlSize(.large).buttonStyle(.borderedProminent).disabled(!store.canExport)
            }

            if !store.canExport && !store.exporting {
                Text("Run a scan or record a manual check to start a report. If you’ve already reset the Mac, you can reopen an earlier export.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Choose a scan") { store.navigate(.inspect) }
                    Button("Reopen report…", action: store.reopen)
                }
            } else {
                decision(review)
                if !review.critical.isEmpty {
                    bulletList("Stop and resolve", review.critical, color: .red)
                }
                if !review.securityReview.isEmpty {
                    bulletList("Security checks to review", review.securityReview, color: .orange)
                }
                if !review.outstandingOwnership.isEmpty {
                    FormGroup(title: "Before you pay") {
                        Text("\(review.outstandingOwnership.count) required checks remain. Ask the seller to show these steps in person.")
                            .foregroundStyle(.secondary)
                        ForEach(review.outstandingOwnership.indices, id: \.self) { i in
                            Label(review.outstandingOwnership[i], systemImage: "circle")
                        }
                        Button("Verify ownership") { store.navigate(.ownership) }
                    }
                }
                if !review.leverage.isEmpty {
                    bulletList("Check repair costs and claims", review.leverage, color: .orange)
                }
                if !review.missingEvidence.isEmpty {
                    DisclosureGroup("Evidence still needed for scoring (\(review.missingEvidence.count))") {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("These items are separate from proof of ownership. Leave an item unresolved if this Mac cannot supply it.")
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            ForEach(review.missingEvidence, id: \.self) { item in
                                Label(item, systemImage: "circle.dotted")
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
                    }
                }
                FormGroup(title: "Condition by area") {
                    VStack(spacing: 0) {
                        ForEach(review.categories) { item in
                            HStack(spacing: 12) {
                                Image(systemName: item.area.symbol).frame(width: 24).foregroundStyle(.secondary)
                                Text(item.area.title).fontWeight(.medium)
                                Spacer()
                                if item.unverified > 0 {
                                    Text("\(item.unverified) open").font(.callout).foregroundStyle(.secondary)
                                }
                                StatusLabel(status: item.status).frame(width: 156, alignment: .trailing)
                            }.padding(.vertical, 10)
                            Divider()
                        }
                    }
                    Text("An area can have both successful tests and missing evidence. Open the detailed results before relying on any rating.")
                        .foregroundStyle(.secondary).font(.callout)
                    HStack {
                        Button("View results") { store.navigate(.results) }
                        Button("Continue hands-on tests") { store.navigate(.physical) }
                        Button("Apple Diagnostics") { store.navigate(.diagnostics) }
                    }
                    DisclosureGroup("How scoring works", isExpanded: $showScoring) {
                        Text(Assessment.rubric).foregroundStyle(.secondary).padding(.top, 8)
                    }
                }
                FormGroup(title: "Get an independent price estimate") {
                    Text("The ZIP includes report.html for offline reading, machine-readable results and a buying prompt. Review it first. From your own device, attach the redacted report.json and ai-analysis-prompt.md to a web-enabled AI. Ask for local comparable sales and repair quotes.")
                        .fixedSize(horizontal: false, vertical: true)
                    Text("MacCheck does not upload anything or estimate prices without evidence.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Edit seller details") { store.navigate(.listing) }
                        Spacer()
                        Text(store.session.seller.asking).monospacedDigit().font(.headline)
                    }
                }
            }
        }
    }

    private func decision(_ review: Assessment) -> some View {
        let tint = review.critical.isEmpty ? Color.inspection : Color.red
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(review.decision).font(.system(size: 25, weight: .semibold))
                Spacer()
                Text(review.score.map { "\($0) / 100" } ?? "Not scored")
                    .font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
            }
            Text(review.guidance).lineSpacing(2)
            Text(review.scoreReason).font(.callout).foregroundStyle(.secondary)
            Divider()
            Text(Assessment.limits).font(.callout).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 15))
    }

    private func bulletList(_ title: String, _ items: [String], color: Color) -> some View {
        FormGroup(title: title) {
            ForEach(items.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(color)
                    Text(verbatim: items[i]).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct ExportDialog: View {
    @ObservedObject var store: InspectionStore
    @State private var identifiers = false
    @State private var notes = false
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Label("Export inspection", systemImage: "doc.zipper")
                .font(.title2.weight(.semibold))
            Text("Your ZIP includes device specifications, inspection results and any price, city or country you entered. Check these details before sharing.")
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Toggle(isOn: $identifiers) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Include private device identifiers").fontWeight(.medium)
                    Text("Adds available serial numbers. Only include these with the owner’s permission. Keep this copy private.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Toggle(isOn: $notes) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Include free-form notes").fontWeight(.medium)
                    Text("Your notes could contain personal details. Automatic masking cannot catch every name or identifier.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
            Label(identifiers || notes ? "Review carefully. The ZIP is not encrypted." : "Serials and free-form notes will be omitted.",
                  systemImage: identifiers || notes ? "exclamationmark.triangle" : "lock")
                .foregroundStyle(identifiers || notes ? Color.orange : Color.inspection)
            if store.session.resumed {
                Text("Reopened files are untrusted. Check any imported text for personal details. Information previously redacted cannot be restored.").font(.callout)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(identifiers ? "Save private ZIP…" : "Choose destination…") {
                    let options = ExportOptions(includeIdentifiers: identifiers, includeNotes: notes)
                    dismiss()
                    DispatchQueue.main.async { store.export(options) }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!store.canExport)
            }
        }
        .toggleStyle(.checkbox)
        .controlSize(.large)
        .padding(25)
        .frame(width: 500)
    }
}
