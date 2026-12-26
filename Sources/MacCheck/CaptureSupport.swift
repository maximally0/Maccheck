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
                let resumed = try verifyFiles(report)
                guard resumed.resumed, resumed.completed == store.session.completed else { throw RenderError.importState }
                guard !resumed.measurements.contains(where: { $0.sensitive && $0.value != "[redacted]" })
                else { throw RenderError.redaction }
                print("Live runner Quick Scan: \(store.session.completed.count) checks and \(resumed.measurements.count) observations. Report reopened with identifiers masked.")
                try await Task.sleep(nanoseconds: 700_000_000)
                try snapshot(view, name: "results", directory: directory)
                store.navigate(.report)
                try await Task.sleep(nanoseconds: 800_000_000)
                try snapshot(view, name: "review", directory: directory)
                if ProcessInfo.processInfo.environment["MACCHECK_CHECK_CANCELLATION"] == "1" {
                    try await cancelLiveRun(store, view: view, directory: directory)
                }
                print("Captured actual MacCheck screens.")
                exit(0)
            } catch {
                print("Capture failed: \(error)")
                exit(1)
            }
        }
    }

    private static func cancelLiveRun(_ store: InspectionStore, view: NSView, directory: URL) async throws {
        guard !ScanPlan.shouldStop(after: store.session.measurements) else {
            print("Skipped app cancellation check because a safety check stopped the scan.")
            return
        }
        store.startCancellationCheck()
        for _ in 0..<300 {
            if !store.isRunning || (store.active == .cpu && store.live.values.count >= 10) { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard store.session.phase != .stopped else {
            print("Safety stop before cancellation check, no further load.")
            return
        }
        guard store.active == .cpu, store.live.values.count >= 10 else { throw RenderError.partial }
        try await Task.sleep(nanoseconds: 150_000_000)
        try snapshot(view, name: "live", directory: directory)
        store.cancel()
        for _ in 0..<100 where store.isRunning {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let partial = try verifyFiles(Report(store.session))
        guard partial.phase == .cancelled, partial.assessment().score == nil,
              partial.measurements.contains(where: {
                  $0.id == "cpu.single.partial" && $0.status == .inconclusive && $0.samples.count >= 10
              }) else { throw RenderError.partial }
        print("The live app cancelled CPU work, retained completed windows and reopened an unscored partial report.")
    }

    /// Exercise the app's actual export and reopen APIs in a fresh private directory.
    /// Leave only screenshots in the uploaded artifact.
    private static func verifyFiles(_ report: Report) throws -> Inspection {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("MacCheck-test-" + UUID().uuidString)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: folder) }
        let zip = folder.appendingPathComponent("report.zip")
        let json = folder.appendingPathComponent("report.json")
        let link = folder.appendingPathComponent("link.json")
        let contents = try report.zip()
        try ReportFile.write(contents, to: zip)
        guard (try? ReportFile.write(Data(), to: zip)) == nil,
              try Data(contentsOf: zip) == contents else { throw RenderError.fileSafety }
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-qq", "-j", zip.path, "maccheck-report/report.json", "-d", folder.path]
        try unzip.run()
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else { throw RenderError.fileSafety }
        try manager.createSymbolicLink(at: link, withDestinationURL: json)
        guard (try? ReportFile.openInspection(at: link)) == nil else { throw RenderError.fileSafety }
        let session = try ReportFile.openInspection(at: json)
        print("App exported a live ZIP, refused overwrite and symlink import, and reopened the extracted report.")
        return session
    }

    private static func snapshot(_ view: NSView, name: String, directory: URL) throws {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw RenderError.bitmap }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]), data.count > 10_000 else { throw RenderError.bitmap }
        try data.write(to: directory.appendingPathComponent(name + ".png"), options: .atomic)
        // Some system materials can be composited outside the cached view surface.
        // Reject captures where an entire scrolling pane is transparent.
        var covered = 0
        for x in 3...9 {
            for y in 2...8 {
                let alpha = bitmap.colorAt(x: bitmap.pixelsWide * x / 10, y: bitmap.pixelsHigh * y / 10)?.alphaComponent ?? 0
                if alpha > 0.5 { covered += 1 }
            }
        }
        print("Native view \(name) has \(covered)/49 opaque interior samples.")
        guard covered >= 36 else { throw RenderError.transparent }
    }

    enum RenderError: Error { case window, bitmap, transparent, keyboard, inspection, fileSafety, importState, redaction, partial }
}
#endif
