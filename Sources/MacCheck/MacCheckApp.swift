import AppKit
import SwiftUI
import MacCheckCore

@main
struct MacCheckApp: App {
    @NSApplicationDelegateAdaptor(MacCheckDelegate.self) private var delegate
    @StateObject private var store = InspectionStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("MacCheck", id: "inspection") {
            InspectorRoot(store: store)
                .tint(.inspection)
                .frame(minWidth: 986, minHeight: 646)
                .onAppear {
                    delegate.store = store
                    delegate.restore = { [openWindow] in openWindow(id: "inspection") }
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    #if DEBUG
                    CaptureSupport.runIfRequested(store: store)
                    #endif
                }
        }
        .defaultSize(width: 1130, height: 758)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Inspection", action: store.newSession)
                    .keyboardShortcut("n")
                    .disabled(store.isRunning || store.exporting)
                Button("Reopen Report…", action: store.reopen)
                    .keyboardShortcut("o")
                    .disabled(store.isRunning || store.exporting)
                Button("Export Report…") { store.exportSheet = true }
                    .keyboardShortcut("e")
                    .disabled(!store.canExport)
            }
            CommandMenu("Inspection") {
                ForEach(Page.allCases) { page in
                    Button(page.title) { store.navigate(page) }
                }
                Divider()
                Button("Cancel Scan", action: store.cancel)
                    .disabled(!store.isRunning || store.cancelling)
                    .keyboardShortcut(".", modifiers: .command)
            }
        }
    }
}

@MainActor
final class MacCheckDelegate: NSObject, NSApplicationDelegate {
    weak var store: InspectionStore?
    var restore: (() -> Void)?
    private func showInspection(_ window: NSWindow?) {
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
        } else {
            DispatchQueue.main.async { [weak self] in self?.restore?() }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store else { return .terminateNow }
        let window = sender.windows.first { $0.title == "MacCheck" }
        if store.exporting {
            showInspection(window)
            store.message = "Wait for export to finish before closing."
            return .terminateCancel
        }
        if store.dirty || store.isRunning {
            let alert = NSAlert()
            alert.messageText = store.isRunning ? "Stop the inspection and quit?" : "Quit without saving this inspection?"
            alert.informativeText = "Unsaved results and notes will be lost. Export a report to keep a copy."
            alert.addButton(withTitle: "Keep working")
            alert.addButton(withTitle: "Quit")
            guard alert.runModal() == .alertSecondButtonReturn else {
                showInspection(window)
                return .terminateCancel
            }
        }
        if store.isRunning {
            store.cancel()
            Task { @MainActor in
                while store.isRunning { try? await Task.sleep(nanoseconds: 100_000_000) }
                sender.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        return .terminateNow
    }
}

extension Color {
    static var inspection: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
                return NSColor(srgbRed: 0.27, green: 0.80, blue: 0.71, alpha: 1)
            }
            return NSColor(srgbRed: 0.035, green: 0.42, blue: 0.39, alpha: 1)
        })
    }
    static var separator: Color { Color(nsColor: .separatorColor) }
}

struct InspectorRoot: View {
    @ObservedObject var store: InspectionStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(store: store).frame(width: 216)
            Rectangle().fill(.primary.opacity(0.12)).frame(width: 1)
            VStack(spacing: 0) {
                if store.session.resumed {
                    NoticeStrip(text: Report.resumeWarning, icon: "doc.badge.clock", color: .orange)
                }
                if store.session.physicalSafetyStop {
                    NoticeStrip(text: "Stop using or charging this Mac. Seek service for the suspected safety issue.", icon: "exclamationmark.triangle.fill", color: .red)
                }
                if let message = store.message {
                    HStack {
                        Text(message).fontWeight(.medium)
                        Spacer()
                        if let saved = store.saved {
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
                        }
                        Button { store.message = nil } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Dismiss")
                    }
                    .padding(.horizontal, 24).padding(.vertical, 10)
                    .background(Color.inspection.opacity(0.1))
                }
                detail
                    .modifier(InspectionScrollEdges())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .id(store.page)
                    .transition(.opacity)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: store.page)
                if store.isRunning && store.page != .inspect {
                    Divider()
                    HStack {
                        ProgressView().controlSize(.small)
                        Text(store.active?.title ?? "Running checks").font(.callout)
                        Spacer()
                        Button("Show progress") { store.navigate(.inspect) }
                        Button("Cancel", role: .destructive, action: store.cancel).disabled(store.cancelling)
                    }
                    .padding(14)
                }
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .sheet(isPresented: $store.exportSheet) { ExportDialog(store: store) }
        .alert("MacCheck", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
    }

    @ViewBuilder private var detail: some View {
        switch store.page {
        case .inspect: RunView(store: store)
        case .listing: ListingView(store: store)
        case .results: ResultsView(store: store)
        case .ownership: guided(.ownership)
        case .physical: guided(.physical)
        case .diagnostics: guided(.appleDiagnostics)
        case .report: ReviewView(store: store)
        }
    }

    private func guided(_ section: ManualSection) -> some View {
        PhysicalView(responses: store.binding(\.manual), codes: store.binding(\.codes),
                     appleSilicon: store.isAppleSilicon, section: section, active: store.active)
    }
}

/// The inspection window has no toolbar above the content. Keep the scroll surface
/// independent of the translucent window chrome, including when rendering for print.
private struct InspectionScrollEdges: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top).padding(.top, 4)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

struct NoticeStrip: View {
    let text: String
    let icon: String
    let color: Color
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).foregroundStyle(color)
            Text(text).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(.horizontal, 26).padding(.vertical, 12)
        .background(color.opacity(0.09))
    }
}

private struct Sidebar: View {
    @ObservedObject var store: InspectionStore
    @State private var hover: Page?
    private var appImage: NSImage {
        #if DEBUG
        if let icon = ProcessInfo.processInfo.environment["MACCHECK_CAPTURE_ICON"],
           let image = NSImage(contentsOfFile: icon) { return image }
        #endif
        if let image = NSImage(named: "AppIcon") { return image }
        return NSApp.applicationIconImage
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: appImage)
                    .resizable().interpolation(.high).frame(width: 43, height: 43)
                    .accessibilityHidden(true)
                Text("MacCheck").font(.system(size: 20, weight: .semibold, design: .rounded))
            }
            .padding(.leading, 5).padding(.top, 16).padding(.bottom, 24)
            group("Inspection", [.inspect, .listing, .results])
            group("Verify together", [.physical, .ownership, .diagnostics])
            group("Finish", [.report])
            Spacer(minLength: 18)
            if store.canExport || store.exporting {
                Button {
                    store.exportSheet = true
                } label: {
                    Label(store.exporting ? "Saving…" : store.isRunning ? "Export partial ZIP" : "Export report",
                          systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .disabled(store.exporting)
                .controlSize(.large)
                .padding(.bottom, 13)
            }
            Divider().padding(.bottom, 8)
            Group {
                Button(action: store.newSession) { Label("New inspection", systemImage: "plus") }
                Button(action: store.reopen) { Label("Reopen report…", systemImage: "folder") }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .disabled(store.isRunning || store.exporting)
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                Text("Local only")
                Spacer()
                Text("v\(MacCheckVersion.app)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.top, 16).padding(.bottom, 18)
        }
        .padding(.horizontal, 12)
        .background(SidebarMaterial().ignoresSafeArea())
    }

    @ViewBuilder private func group(_ name: String, _ pages: [Page]) -> some View {
        Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            .padding(.leading, 11).padding(.bottom, 5)
        ForEach(pages) { item in
            let selected = item == store.page
            Button { store.navigate(item) } label: {
                HStack(spacing: 9) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(Color.inspection)
                        .frame(width: 21)
                    Text(item.title).fontWeight(selected ? .semibold : .regular)
                    Spacer(minLength: 0)
                    if item == .results && !store.session.measurements.isEmpty {
                        Text("\(store.session.measurements.count)").font(.caption).foregroundStyle(.secondary)
                    } else if item == .inspect && store.isRunning {
                        ProgressView().controlSize(.mini)
                    } else if item == .ownership && !store.session.manual.isEmpty {
                        let remaining = ManualCatalog.items.filter { $0.required && store.session.manual[$0.id]?.status != .passed }.count
                        if remaining == 0 { Image(systemName: "checkmark").foregroundStyle(.secondary) }
                    }
                }
                .padding(.horizontal, 10).frame(height: 34)
                .contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? Color.inspection.opacity(0.15) : Color.primary.opacity(hover == item ? 0.045 : 0)))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .onHover { hover = $0 ? item : nil }
        }
        Color.clear.frame(height: 17)
    }
}

private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.state = .active
        view.blendingMode = .behindWindow
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
