#if DEBUG
import AppKit
import MacCheckCore

/// CI renders the actual app's content view. No screen recording, simulated results, or seller data.
@MainActor
enum CaptureSupport {
    private static var started = false
    static func runIfRequested(store: InspectionStore) {
        guard !started, let path = ProcessInfo.processInfo.environment["MACCHECK_CAPTURE_DIRECTORY"],
              path.hasPrefix("/"), ProcessInfo.processInfo.environment["CI"] == "true" else { return }
        started = true
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible }),
                      let view = window.contentView else { throw RenderError.window }
                window.setContentSize(NSSize(width: 1130, height: 758))
                window.center()
                window.makeKeyAndOrderFront(nil)
                if let icon = ProcessInfo.processInfo.environment["MACCHECK_CAPTURE_ICON"],
                   let image = NSImage(contentsOfFile: icon) {
                    NSApp.applicationIconImage = image
                }
                let views: [(String, Page, NSAppearance.Name)] = [
                    ("scan", .inspect, .aqua), ("seller", .listing, .aqua),
                    ("hands-on", .physical, .aqua), ("ownership", .ownership, .darkAqua),
                    ("diagnostics", .diagnostics, .aqua), ("scan-dark", .inspect, .darkAqua)
                ]
                for (name, page, appearance) in views {
                    NSApp.appearance = NSAppearance(named: appearance)
                    window.appearance = NSAppearance(named: appearance)
                    store.navigate(page)
                    try await Task.sleep(nanoseconds: 850_000_000)
                    try snapshot(view, name: name, directory: directory)
                    if page == .physical {
                        PhysicalCaptureSupport.showKeyboard()
                        try await Task.sleep(nanoseconds: 900_000_000)
                        try snapshot(view, name: "keyboard", directory: directory)
                        let keyboardOK = PhysicalCaptureSupport.checkKeyResponses(in: view)
                        print("Focused key view responded to local test events: \(keyboardOK)")
                        guard keyboardOK else { throw RenderError.keyboard }
                    }
                }
                NSApp.appearance = NSAppearance(named: .aqua)
                window.appearance = NSAppearance(named: .aqua)
                store.startRunnerCheck()
                for _ in 0..<800 where store.isRunning {
                    try await Task.sleep(nanoseconds: 200_000_000)
                }
                guard !store.isRunning, store.session.started != nil,
                      !store.session.measurements.isEmpty else { throw RenderError.inspection }
                let report = Report(store.session)
                let resumed = try Report.reopen(Report.encode(report))
                guard resumed.resumed, resumed.completed == store.session.completed else { throw RenderError.importState }
                guard !resumed.measurements.contains(where: { $0.sensitive && $0.value != "[redacted]" })
                else { throw RenderError.redaction }
                print("Live runner Quick Scan: \(store.session.completed.count) checks and \(resumed.measurements.count) observations. Report reopened with identifiers masked.")
                try await Task.sleep(nanoseconds: 700_000_000)
                try snapshot(view, name: "results", directory: directory)
                store.navigate(.report)
                try await Task.sleep(nanoseconds: 800_000_000)
                try snapshot(view, name: "review", directory: directory)
                print("Captured actual MacCheck screens.")
                exit(0)
            } catch {
                print("Capture failed: \(error)")
                exit(1)
            }
        }
    }

    private static func snapshot(_ view: NSView, name: String, directory: URL) throws {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw RenderError.bitmap }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]), data.count > 10_000 else { throw RenderError.bitmap }
        try data.write(to: directory.appendingPathComponent(name + ".png"), options: .atomic)
    }

    enum RenderError: Error { case window, bitmap, keyboard, inspection, importState, redaction }
}
#endif
