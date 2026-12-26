import AppKit
import SwiftUI
import UniformTypeIdentifiers
import MacCheckCore

enum Page: String, CaseIterable, Identifiable {
    case inspect, listing, results, physical, ownership, diagnostics, report
    var id: String { rawValue }
    var title: String {
        switch self {
        case .inspect: return "Scan this Mac"
        case .listing: return "Seller details"
        case .results: return "Test results"
        case .physical: return "Hands-on tests"
        case .ownership: return "Ownership"
        case .diagnostics: return "Apple Diagnostics"
        case .report: return "Review & export"
        }
    }
    var symbol: String {
        switch self {
        case .inspect: return "viewfinder"
        case .listing: return "tag"
        case .results: return "waveform.path.ecg"
        case .physical: return "hand.tap"
        case .ownership: return "lock.shield"
        case .diagnostics: return "stethoscope"
        case .report: return "doc.text"
        }
    }
}

struct LiveSeries: Equatable {
    var label = ""
    var unit = ""
    var values: [Double] = []
    mutating func add(_ label: String, value: Double, unit: String) {
        guard value.isFinite else { return }
        if self.label != label || self.unit != unit { values.removeAll(keepingCapacity: true) }
        self.label = label
        self.unit = unit
        values.append(value)
        if values.count > 100 { values.removeFirst(values.count - 100) }
    }
}

@MainActor
final class InspectionStore: ObservableObject {
    @Published var page: Page = .inspect
    @Published var session = Inspection()
    @Published var mode: Mode = .quick
    @Published var selection = Mode.quick.checks
    @Published var active: Check?
    @Published var fraction = 0.0
    @Published var activity = ""
    @Published var live = LiveSeries()
    @Published var cancelling = false
    @Published var exporting = false
    @Published var exportSheet = false
    @Published var saved: URL?
    @Published var message: String?
    @Published var error: String?
    @Published var dirty = false

    private var cancellation = Cancellation()
    private let worker = DispatchQueue(label: "app.maccheck.inspection", qos: .userInitiated)
    private var requestID = UUID()
    private var stoppingForSafety = false
    private var revision = 0
    private var activityToken: NSObjectProtocol?

    var isRunning: Bool { session.phase == .running }
    var canExport: Bool { !exporting && (session.started != nil || !session.manual.isEmpty || !session.codes.isEmpty || session.seller != SellerInfo()) }
    var isAppleSilicon: Bool {
        if let arch = session.result("hardware.architecture") { return arch == "arm64" }
        #if arch(arm64)
        return true
        #else
        var supportsARM: Int32 = 0
        var size = MemoryLayout.size(ofValue: supportsARM)
        return sysctlbyname("hw.optional.arm64", &supportsARM, &size, nil, 0) == 0 && supportsARM == 1
        #endif
    }
    var plan: ScanPlan {
        isRunning ? ScanPlan(mode: session.mode, selection: Set(session.selected)) : ScanPlan(mode: mode, selection: selection)
    }
    var progress: Double { plan.progress(active: active, fraction: fraction, finished: session.completed) }
    var remainingSeconds: Double { plan.estimatedSeconds * (1 - progress) }

    func choose(_ mode: Mode) {
        guard !isRunning else { return }
        self.mode = mode
        selection = mode.checks
    }

    func changed() {
        dirty = true
        saved = nil
        revision += 1
        if isRunning && session.physicalSafetyStop {
            stoppingForSafety = true
            cancel()
        }
    }

    func binding<T>(_ key: WritableKeyPath<Inspection, T>) -> Binding<T> {
        Binding(get: { self.session[keyPath: key] }, set: { self.session[keyPath: key] = $0; self.changed() })
    }

    func navigate(_ page: Page) {
        self.page = page
        message = nil
    }

    func begin() {
        guard !isRunning, !exporting, !selection.isEmpty, !session.physicalSafetyStop else { return }
        guard !session.resumed else {
            error = "Start a new inspection before scanning this Mac. A reopened report always describes the earlier session."
            return
        }
        let next = plan
        let confirm = NSAlert()
        confirm.messageText = session.started == nil ? "Start \(mode.title)?" : "Replace this scan’s measurements?"
        confirm.informativeText = (session.started == nil ? "" : "Export first if you need the previous results. Keep this Mac’s seller details and your manual checks.\n\n") + next.safetyText
        confirm.addButton(withTitle: "Start scan")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        startConfirmed(next)
    }

    #if DEBUG
    func startRunnerCheck() {
        guard ProcessInfo.processInfo.environment["CI"] == "true", !isRunning else { return }
        choose(.quick)
        startConfirmed(plan)
    }

    func startCancellationCheck() {
        guard ProcessInfo.processInfo.environment["CI"] == "true", !isRunning,
              ProcessInfo.processInfo.environment["MACCHECK_CHECK_CANCELLATION"] == "1" else { return }
        choose(.standard)
        selection = [.cpu]
        startConfirmed(plan)
    }
    #endif

    private func startConfirmed(_ next: ScanPlan) {
        requestID = UUID()
        session.mode = mode
        session.selected = next.checks
        session.completed = []
        session.measurements = []
        session.phase = .running
        session.started = Date()
        session.ended = nil
        message = nil
        cancellation = Cancellation()
        stoppingForSafety = false
        cancelling = false
        changed()
        page = .inspect
        activityToken = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled],
                                                               reason: "Running local MacCheck diagnostics")
        startNext()
    }

    private func startNext() {
        guard isRunning else { return }
        if cancellation.requested { finish(stoppingForSafety ? .stopped : .cancelled); return }
        if ScanPlan.shouldStop(after: session.measurements) { finish(.stopped); return }
        guard let check = session.selected.first(where: { !session.completed.contains($0) }) else {
            finish(.completed)
            return
        }
        active = check
        fraction = 0
        live = LiveSeries()
        activity = "Preparing \(check.title.lowercased())"
        if check == .discharge {
            let prompt = NSAlert()
            prompt.messageText = "Ready for the unplugged test?"
            prompt.informativeText = "With permission, disconnect all power sources. Wait for the battery menu to show battery power. Start above 30% charge. Keep brightness fixed. Move the pointer occasionally to keep the screen on. Leave other apps idle for ten minutes. The test stops at 20% or if charging resumes."
            prompt.addButton(withTitle: "Start unplugged test")
            prompt.addButton(withTitle: "Skip test")
            guard prompt.runModal() == .alertFirstButtonReturn else {
                session.measurements.append(Finding("battery.discharge", .battery, check.title, "Skipped by buyer", status: .skipped, source: "MacCheck"))
                finish(.completed)
                return
            }
        }
        let token = cancellation
        let id = requestID
        let currentMode = session.mode
        let prior = session.measurements
        worker.async { [weak self] in
            let context = RunContext(mode: currentMode, isCancelled: { token.requested }, progress: { [weak self] progress, label in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.requestID == id, self.active == check, !self.cancelling else { return }
                    self.fraction = max(self.fraction, min(1, max(0, progress)))
                    self.activity = label
                }
            }, sample: { [weak self] label, value, unit in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.requestID == id, self.active == check, !self.cancelling else { return }
                    self.live.add(label, value: value, unit: unit)
                }
            }, prior: prior)
            let rows = autoreleasepool { ScanPlan.run(check, context: context) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.requestID == id, self.active == check else { return }
                self.session.measurements.append(contentsOf: rows)
                self.changed()
                if token.requested {
                    self.finish(self.stoppingForSafety ? .stopped : .cancelled)
                    return
                }
                self.session.completed.append(check)
                self.startNext()
            }
        }
    }

    func cancel() {
        guard isRunning else { return }
        cancellation.cancel()
        cancelling = true
        activity = "Stopping safely…"
    }

    private func finish(_ phase: Phase) {
        if let activityToken { ProcessInfo.processInfo.endActivity(activityToken) }
        activityToken = nil
        session.ended = Date()
        session.phase = phase
        cancelling = false
        active = nil
        fraction = 0
        activity = ""
        changed()
        if page == .inspect { page = .results }
    }

    func newSession() {
        guard !isRunning, !exporting, canReplace() else { return }
        reset()
    }

    private func reset() {
        session = Inspection()
        dirty = false
        message = nil
        saved = nil
        page = .inspect
        live = LiveSeries()
        choose(.quick)
    }

    func canReplace() -> Bool {
        guard dirty else { return true }
        let alert = NSAlert()
        alert.messageText = "Discard unsaved inspection details?"
        alert.informativeText = "MacCheck does not save in the background. Export a report first to keep these results."
        alert.addButton(withTitle: "Keep working")
        alert.addButton(withTitle: "Discard")
        return alert.runModal() == .alertSecondButtonReturn
    }

    func reopen() {
        guard !exporting && !isRunning else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Unzip your own MacCheck report and select report.json. Only reopen a file you trust."
        guard panel.runModal() == .OK, let url = panel.url, canReplace() else { return }
        do {
            let imported = try ReportFile.openInspection(at: url)
            reset()
            session = imported
            page = .report
        } catch {
            self.error = "Could not reopen the inspection. Choose a MacCheck report.json exported by this version, up to 8 MiB."
        }
    }

    func export(_ options: ExportOptions) {
        guard canExport else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.canCreateDirectories = true
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd-HHmmss"
        let kind = options.includeIdentifiers ? "Private" : "Report"
        panel.nameFieldStringValue = "MacCheck-\(kind)-\(stamp.string(from: Date())).zip"
        panel.message = "Save a new ZIP on your own drive. Avoid a synced folder or the seller’s Desktop."
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let snapshot = session
        let exportRevision = revision
        exporting = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let data = try Report(snapshot, options: options).zip()
                try ReportFile.write(data, to: destination)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.exporting = false
                    if self.revision == exportRevision && !self.isRunning {
                        self.dirty = false
                        self.saved = destination
                    }
                    self.message = snapshot.phase == .running ? "Partial report saved. Export again after the scan." : "Report saved. Keep it off the seller’s Mac."
                }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.exporting = false
                    self?.error = "Could not save the report. Choose a new filename on a writable drive with free space. Existing files stay unchanged."
                }
            }
        }
    }
}

enum ReportFile {
    static func openInspection(at url: URL) throws -> Inspection {
        guard url.isFileURL, url.pathExtension.lowercased() == "json" else { throw ReportError.invalid }
        let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { throw ReportError.invalid }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0,
              (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              metadata.st_size > 0, metadata.st_size <= Report.maximumBytes else { throw ReportError.invalid }
        let data = try handle.read(upToCount: Report.maximumBytes + 1) ?? Data()
        guard data.count == metadata.st_size else { throw ReportError.invalid }
        return try Report.reopen(data)
    }

    static func write(_ bytes: Data, to url: URL) throws {
        guard url.isFileURL, url.pathExtension.lowercased() == "zip" else { throw ReportError.invalid }
        let descriptor = open(url.path, O_CREAT | O_WRONLY | O_EXCL | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
        guard descriptor >= 0 else { throw ReportError.archive }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try file.write(contentsOf: bytes)
            try file.synchronize()
            try file.close()
        } catch {
            try? file.close()
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
}
