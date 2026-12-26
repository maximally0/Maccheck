import SwiftUI
import MacCheckCore

struct ListingView: View {
    @ObservedObject var store: InspectionStore
    private var seller: Binding<SellerInfo> { store.binding(\.seller) }
    private var mismatches: [Finding] {
        store.session.seller.discrepancies(store.session.measurements).filter { $0.status.needsReview }
    }
    var body: some View {
        ScrollingPage {
            PageHeading(title: "Seller details", description: "Enter what the listing promises. Leave unknown fields blank. MacCheck compares the claims with observed values as you type.")
            if !mismatches.isEmpty {
                NoticeStrip(text: mismatches.map(\.title).joined(separator: ", ") + " · Check against the Mac.",
                            icon: "exclamationmark.triangle", color: .orange)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            FormGroup(title: "Offer and location") {
                HStack(spacing: 18) {
                    input("Asking price", "e.g. 55000", seller.price)
                    input("Currency", "INR", seller.currency).frame(width: 90)
                    input("Country", "India", seller.country)
                    input("City", "Optional", seller.city)
                }
                HStack(spacing: 18) {
                    menu("Condition", seller.condition, SellerInfo.conditions)
                    menu("Warranty", seller.warranty, SellerInfo.warranties)
                    menu("Repair history", seller.repairs, SellerInfo.repairOptions)
                }
            }
            FormGroup(title: "Advertised specifications") {
                HStack(spacing: 18) {
                    input("Model, size and year", "MacBook Air 13 2024", seller.model)
                    input("Chip", "M3, M3 Pro or i5", seller.chip)
                    input("Model identifier", "Mac15,12", seller.identifier)
                }
                HStack(spacing: 18) {
                    input("Memory (GB)", "16", seller.memoryGB)
                    input("Storage (GB)", "512", seller.storageGB)
                    input("CPU cores", "8", seller.cpuCores)
                    input("GPU cores", "10", seller.gpuCores)
                }
                HStack(spacing: 18) {
                    input("Order number", "e.g. MLY13HN/A", seller.orderNumber)
                    input("Battery health (%)", "e.g. 93", seller.batteryHealth)
                    input("Battery cycles", "e.g. 185", seller.batteryCycles)
                }
                HStack(alignment: .bottom, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Claimed serial number").fontWeight(.medium)
                        SecureField("Optional", text: bounded(seller.serial, 32))
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.large)
                            .accessibilityLabel("Seller-provided serial number")
                    }.frame(width: 230)
                    Text("Found on the invoice or original box. Compared locally and omitted from standard reports. Enter 1000 GB for 1 TB.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                let invalid = store.session.seller.invalidFields
                if !invalid.isEmpty {
                    Label("Check the format of \(invalid.joined(separator: ", ")). Invalid entries will be omitted.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            FormGroup(title: "Included accessories") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 10) {
                    ForEach(SellerInfo.accessoryOptions, id: \.self) { item in
                        Toggle(item, isOn: accessory(item)).toggleStyle(.checkbox)
                    }
                }
            }
            FormGroup(title: "Other seller claims and repairs") {
                TextField("e.g. Battery replaced last year, warranty ends in May", text: bounded(seller.notes, 1024), axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(3...6)
                Text("Omitted from the ZIP unless you include notes. Keep names, addresses, passwords and contact details out.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button(store.session.started == nil ? "Choose a scan" : "Review results") {
                    store.navigate(store.session.started == nil ? .inspect : .results)
                }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
    }
    private func accessory(_ item: String) -> Binding<Bool> {
        Binding(get: { seller.wrappedValue.accessories.contains(item) }, set: { flag in
            var existing = seller.wrappedValue.accessories.filter { $0 != item }
            if flag { existing.append(item) }
            seller.wrappedValue.accessories = existing
        })
    }
    private func bounded(_ binding: Binding<String>, _ limit: Int = 96) -> Binding<String> {
        Binding(get: { binding.wrappedValue }, set: { binding.wrappedValue = String($0.prefix(limit)) })
    }
    private func input(_ label: String, _ example: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).fontWeight(.medium)
            TextField(example, text: bounded(value))
                .accessibilityLabel(label).textFieldStyle(.roundedBorder).controlSize(.large)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func menu(_ label: String, _ binding: Binding<String>, _ values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).fontWeight(.medium)
            Picker(label, selection: binding) {
                ForEach(values, id: \.self) { Text($0).tag($0) }
            }.labelsHidden().controlSize(.large).frame(maxWidth: .infinity)
        }
    }
}

struct PageHeading: View {
    let title: String
    let description: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.largeTitle.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(description).font(.system(size: 14)).foregroundStyle(.secondary)
                .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScrollingPage<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 25, content: content)
                .frame(maxWidth: 830, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
        }
    }
}

struct FormGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Divider()
            content()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
