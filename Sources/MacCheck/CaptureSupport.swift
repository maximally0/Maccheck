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
                }
                print("Captured \(views.count) actual MacCheck screens.")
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

    enum RenderError: Error { case window, bitmap }
}
#endif
