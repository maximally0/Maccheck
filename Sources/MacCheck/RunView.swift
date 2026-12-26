import AppKit
import SwiftUI
import MacCheckCore

extension Mode {
    var symbol: String {
        switch self {
        case .quick: return "bolt"
        case .standard: return "checklist"
        case .forensic: return "waveform.path.ecg"
        }
    }
    var blurb: String {
        switch self {
        case .quick: return "Identify the Mac, check battery wear, storage and management."
        case .standard: return "Add CPU, graphics, memory and disk tests. Try the hardware by hand."
        case .forensic: return "Run longer workloads and an optional unplugged battery test."
        }
    }
}

struct RunView: View {
    @ObservedObject var store: InspectionStore
    @State private var expanded = false

    var body: some View {
        Group {
            if store.isRunning {
                LiveInspection(store: store)
            } else if store.session.resumed {
                VStack(spacing: 18) {
                    Image(systemName: "doc.badge.clock").font(.system(size: 42)).foregroundStyle(Color.inspection)
                    Text("Viewing a previous inspection").font(.title)
                    Text("You can add manual checks and Apple Diagnostics codes, then export a new copy.")
                        .foregroundStyle(.secondary)
                    Button("Start a new inspection", action: store.newSession).controlSize(.large)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                configuration
            }
        }
    }

    private var configuration: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    HStack(alignment: .center, spacing: 15) {
                        VStack(alignment: .leading, spacing: 11) {
                            Text("PRE-PURCHASE INSPECTION")
                                .font(.system(size: 11, weight: .bold)).tracking(1.2)
                                .foregroundStyle(Color.inspection)
                            Text("Inspect this Mac")
                                .font(.system(size: 35, weight: .semibold)).tracking(-0.8)
                                .accessibilityAddTraits(.isHeader)
                            Text("Start with a scan. Then test the Mac together and verify ownership before you pay.")
                                .font(.system(size: 15)).lineSpacing(2)
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 465, alignment: .leading)
                        }
                        Spacer(minLength: 10)
                        LaptopArtwork()
                            .frame(width: 190, height: 116)
                            .accessibilityHidden(true)
                    }
                    .padding(.top, 6)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Choose an inspection").font(.headline)
                        VStack(spacing: 0) {
                            ForEach(Mode.allCases) { mode in
                                ModeChoice(mode: mode, selected: store.mode == mode) {
                                    store.choose(mode)
                                }
                                if mode != .forensic { Divider().padding(.leading, 62) }
                            }
                        }
                        .background(Color(nsColor: .controlBackgroundColor).opacity(0.77), in: RoundedRectangle(cornerRadius: 14))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.095)))
                        Text("Time includes your hands-on checks. Automated tests may finish sooner.")
                            .font(.callout).foregroundStyle(.secondary)
                    }

                    DisclosureGroup(isExpanded: $expanded) {
                        VStack(alignment: .leading, spacing: 14) {
                            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 12) {
                                ForEach(Check.allCases) { check in
                                    Toggle(check.title, isOn: selection(check))
                                        .toggleStyle(.checkbox)
                                        .disabled(isRequired(check))
                                }
                            }
                            Text("Safety checks stay on for workloads. Disk tests require disk identification. Extra sensor readings use undocumented, read-only SMC keys. Volume verification is optional and may temporarily slow macOS.")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            Button("Restore defaults") { store.choose(store.mode) }.controlSize(.small)
                        }.padding(.top, 14).padding(.horizontal, 16)
                    } label: {
                        HStack {
                            Text("Customize tests").font(.headline)
                            Spacer()
                            Text("\(store.plan.checks.count) selected").foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    HStack(spacing: 12) {
                        Image(systemName: "tag").font(.title3).foregroundStyle(Color.inspection)
                        Text("Compare this Mac with the seller’s listing.").fontWeight(.medium)
                        Spacer()
                        Button("Seller details") { store.navigate(.listing) }
                    }
                }
                .frame(maxWidth: 780, alignment: .leading)
                .padding(.horizontal, 36).padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }
            Divider()
            HStack(spacing: 15) {
                Label("Get the seller’s permission before starting.", systemImage: "hand.raised")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(action: store.begin) {
                    Label(store.session.started == nil ? "Start scan" : "Run again", systemImage: "play.fill")
                        .fontWeight(.semibold).frame(minWidth: 118).padding(.vertical, 3)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(store.selection.isEmpty || store.session.physicalSafetyStop || store.exporting)
            }
            .padding(.horizontal, 36).padding(.vertical, 18)
        }
    }

    private func isRequired(_ check: Check) -> Bool {
        if store.selection.contains(.sensors) && (check == .hardware || check == .thermal) { return true }
        if check == .thermal || check == .battery { return store.selection.contains(where: \.isWorkload) }
        if check == .storageInfo { return !store.selection.isDisjoint(with: [.storageSpeed, .filesystem]) }
        return false
    }

    private func selection(_ check: Check) -> Binding<Bool> {
        Binding(get: { store.plan.checks.contains(check) }, set: { enabled in
            if enabled { store.selection.insert(check) } else { store.selection.remove(check) }
        })
    }
}

private struct ModeChoice: View {
    let mode: Mode
    let selected: Bool
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 15) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 20, weight: .medium)).frame(width: 29)
                    .foregroundStyle(selected ? Color.inspection : Color.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 10) {
                        Text(mode.title).font(.system(size: 15, weight: .semibold))
                        Text(mode.duration).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Text(mode.blurb).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19))
                    .foregroundStyle(selected ? Color.inspection : Color.secondary.opacity(0.55))
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .frame(minHeight: 75)
            .background(selected ? Color.inspection.opacity(0.085) : Color.primary.opacity(hover ? 0.035 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct LaptopArtwork: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            Ellipse()
                .fill(Color.black.opacity(0.15))
                .frame(width: 160, height: 6).blur(radius: 5).offset(y: 49)
            RoundedRectangle(cornerRadius: 10)
                .fill(LinearGradient(colors: [Color(red: 0.19, green: 0.25, blue: 0.27), Color(red: 0.06, green: 0.10, blue: 0.13)], startPoint: .top, endPoint: .bottom))
                .frame(width: 154, height: 102)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.6), lineWidth: 1))
                .offset(y: -3)
            ZStack {
                LinearGradient(colors: [Color(red: 0.02, green: 0.28, blue: 0.29), Color(red: 0.10, green: 0.59, blue: 0.54)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(.white.opacity(0.10)).frame(width: 170).offset(x: 66, y: 40)
                Circle().fill(.white.opacity(0.09)).frame(width: 104).offset(x: -56, y: -37)
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 44, weight: .light)).foregroundStyle(.white)
            }
            .frame(width: 145, height: 91)
            .clipShape(RoundedRectangle(cornerRadius: 6)).offset(y: -4)
            Capsule().fill(LinearGradient(colors: [.gray, .white, .gray], startPoint: .leading, endPoint: .trailing))
                .frame(width: 184, height: 7).offset(y: 49)
            Capsule().fill(.gray.opacity(0.85)).frame(width: 28, height: 2).offset(y: 47)
        }
        .opacity(scheme == .dark ? 0.95 : 1)
    }
}

private struct LiveInspection: View {
    @ObservedObject var store: InspectionStore
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(store.active?.title ?? "Starting inspection").font(.largeTitle.bold())
                        Spacer()
                        Text("\(Int(store.progress * 100))%").font(.title.monospacedDigit())
                            .foregroundStyle(Color.inspection)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ProgressView(value: store.progress)
                            .animation(reduceMotion ? nil : .linear(duration: 0.22), value: store.progress)
                        HStack {
                            Text(store.activity).foregroundStyle(.secondary)
                            Spacer()
                            Text(estimate).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    if let last = store.live.values.last {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(store.live.label).font(.headline)
                                Spacer()
                                Text("\(last, specifier: "%.2f") \(store.live.unit)")
                                    .monospacedDigit().font(.title3.bold())
                            }
                            TrendLine(values: store.live.values).frame(height: 112)
                        }
                        .padding(20)
                        .background(Color.inspection.opacity(0.065), in: RoundedRectangle(cornerRadius: 16))
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Test queue").font(.headline).padding(.bottom, 12)
                        ForEach(store.session.selected) { check in
                            let done = store.session.completed.contains(check)
                            let active = store.active == check
                            Divider()
                            HStack(spacing: 12) {
                                Image(systemName: check.area.symbol).frame(width: 24)
                                Text(check.title)
                                Spacer()
                                if done {
                                    Label("Finished", systemImage: "checkmark").foregroundStyle(.secondary)
                                } else if active {
                                    ProgressView(value: store.fraction).frame(width: 110)
                                    Text("\(Int(store.fraction * 100))%").monospacedDigit().frame(width: 40)
                                } else { Text("Waiting").foregroundStyle(.tertiary) }
                            }
                            .fontWeight(active ? .semibold : .regular)
                            .foregroundStyle(active ? Color.inspection : Color.primary)
                            .padding(.vertical, 11)
                        }
                    }
                }
                .frame(maxWidth: 780, alignment: .leading)
                .padding(32).frame(maxWidth: .infinity)
            }
            Divider()
            HStack {
                Label("Keep the Mac open and ventilated.", systemImage: "wind").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel scan", role: .destructive, action: store.cancel)
                    .disabled(store.cancelling)
                    .controlSize(.large)
            }.padding(20)
        }
    }

    private var estimate: String {
        let seconds = Int(store.remainingSeconds.rounded(.up))
        return seconds >= 60 ? "About \((seconds + 59) / 60) min left" : "Under a minute left"
    }
}

struct TrendLine: View {
    let values: [Double]
    var body: some View {
        TrendPlot(samples: values)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Measurement trend")
            .accessibilityValue("\(values.count) samples, minimum \(values.min() ?? 0, specifier: "%.2f"), maximum \(values.max() ?? 0, specifier: "%.2f")")
    }
}

/// Draw with AppKit so a performance graph never needs a Metal shader library.
/// SwiftUI Canvas can abort in the legacy Metal loader on a virtual Intel GPU.
private struct TrendPlot: NSViewRepresentable {
    let samples: [Double]

    func makeNSView(context: Context) -> PlotSurface { PlotSurface(frame: .zero) }

    func updateNSView(_ plot: PlotSurface, context: Context) {
        if plot.samples != samples {
            plot.samples = samples
            plot.needsDisplay = true
        }
    }
}

private final class PlotSurface: NSView {
    var samples: [Double] = []

    override func draw(_ dirtyRect: NSRect) {
        guard bounds.width > 8, bounds.height > 8,
              let low = samples.min(), let high = samples.max() else { return }
        let box = bounds.insetBy(dx: 4, dy: 4)
        let grid = NSBezierPath()
        for ratio: CGFloat in [0.1, 0.5, 0.9] {
            let y = box.minY + box.height * ratio
            grid.move(to: NSPoint(x: box.minX, y: y))
            grid.line(to: NSPoint(x: box.maxX, y: y))
        }
        grid.lineWidth = 0.7
        grid.setLineDash([3, 4], count: 2, phase: 0)
        NSColor.secondaryLabelColor.withAlphaComponent(0.22).setStroke()
        grid.stroke()

        let path = NSBezierPath()
        var point = NSPoint.zero
        for (index, sample) in samples.enumerated() {
            let ratio = high == low ? 0.5 : (sample - low) / (high - low)
            point = NSPoint(x: box.minX + box.width * CGFloat(index) / CGFloat(max(1, samples.count - 1)),
                            y: box.minY + box.height * (0.1 + 0.8 * CGFloat(ratio)))
            if index == 0 { path.move(to: point) } else { path.line(to: point) }
        }
        let ink = NSColor(Color.inspection)
        ink.setStroke()
        path.lineWidth = 2
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        path.stroke()
        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)).fill()
    }
}
