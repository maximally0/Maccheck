import SwiftUI
import AppKit
import MacCheckCore

struct PhysicalKeyboardTool: View {
    @StateObject private var session = KeySession()
    @State private var layout = PhysicalKeyboardLayout.ansi

    var body: some View {
        let rows = layout.rows
        let visible = Set(rows.flatMap { $0.map(\.id) })
        let extras = session.seen.subtracting(visible).count
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Keyboard map", systemImage: "keyboard").font(.headline)
                Picker("Physical layout", selection: Binding(
                    get: { layout },
                    set: { value in
                        session.stop()
                        layout = value
                    }
                )) {
                    ForEach(PhysicalKeyboardLayout.allCases, id: \.self) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .labelsHidden()
                .frame(width: 93)
                .help("Choose ANSI for a wide Return key, ISO for a short left Shift, or JIS for Japanese input keys.")
                Spacer()
                Text("\(session.seen.count - extras) keys lit")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button("Clear") { session.clear() }
                    .disabled(session.seen.isEmpty)
                Button(session.active ? "Stop" : "Test keys") { session.toggle() }
                    .buttonStyle(.borderedProminent)
            }

            Text(session.active
                 ? "Tap one key at a time. Press Esc to finish. Avoid typing passwords or shortcuts."
                 : "Choose ANSI for a wide Return key, ISO for a short left Shift or JIS for Japanese input keys. Click the map to start.")
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                ForEach(rows.indices, id: \.self) { i in
                    KeyRow(keys: rows[i], seen: session.seen, down: session.down)
                }
            }
            .padding(7)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(session.active ? Color.inspection : Color.secondary.opacity(0.15), lineWidth: 2))
            .overlay(KeyReceiver(session: session).frame(maxWidth: .infinity, maxHeight: .infinity))

            if extras > 0 {
                Text("Additional key codes outside this layout · \(extras)").font(.caption)
            }
            Text("Positions are approximate. Legends vary by language. Hold Fn or the globe key to try F1–F12, including on a Touch Bar. macOS may reserve keys. No text, key order or map is saved.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear { session.stop() }
    }
}

@MainActor
private final class KeySession: ObservableObject {
    @Published var seen: Set<UInt16> = []
    @Published var down: Set<UInt16> = []
    @Published var active = false
    weak var target: KeyTarget?

    func toggle() {
        if active { stop() } else { target?.start() }
    }

    func stop() { target?.stop() }
    func clear() {
        down.removeAll()
        seen.removeAll()
    }
}

// Only this focused NSView receives events. No event tap, local monitor, global monitor
// or accessibility permission is needed. Never access characters or key combinations.
private struct KeyReceiver: NSViewRepresentable {
    let session: KeySession
    func makeNSView(context: Context) -> KeyTarget {
        let target = KeyTarget()
        session.target = target
        target.session = session
        return target
    }
    func updateNSView(_ nsView: KeyTarget, context: Context) {}
}

private final class KeyTarget: NSView {
    weak var session: KeySession?
    private var armed = false
    override var acceptsFirstResponder: Bool { armed }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        if let window {
            NotificationCenter.default.addObserver(self, selector: #selector(didLoseKeyWindow(_:)),
                                                   name: NSWindow.didResignKeyNotification, object: window)
        } else {
            armed = false
        }
    }

    override func mouseDown(with event: NSEvent) { start() }

    func start() {
        guard let window, window.isKeyWindow else { return }
        armed = true
        if !window.makeFirstResponder(self) { armed = false }
    }

    @objc private func didLoseKeyWindow(_ notification: Notification) { stop() }

    func stop() {
        if window?.firstResponder === self { window?.makeFirstResponder(nil) }
        armed = false
        session?.active = false
    }

    override func becomeFirstResponder() -> Bool {
        guard armed else { return false }
        session?.active = true
        return true
    }

    override func resignFirstResponder() -> Bool {
        armed = false
        session?.down.removeAll()
        session?.active = false
        return true
    }

    private var canReceiveInput: Bool {
        armed && window?.isKeyWindow == true && window?.firstResponder === self &&
            !isHiddenOrHasHiddenAncestor && !visibleRect.isEmpty
    }

    override func keyDown(with event: NSEvent) {
        guard canReceiveInput else { stop(); return }
        guard !event.isARepeat else { return }
        session?.seen.insert(event.keyCode)
        session?.down.insert(event.keyCode)
        if event.keyCode == 53 { stop() }
    }

    override func keyUp(with event: NSEvent) {
        if armed { session?.down.remove(event.keyCode) }
    }

    override func flagsChanged(with event: NSEvent) {
        guard canReceiveInput else { stop(); return }
        // A flags change with no originating key can carry code zero, also the A key.
        guard (54...63).contains(event.keyCode) else { return }
        session?.seen.insert(event.keyCode)
    }

    override func cancelOperation(_ sender: Any?) { stop() }
}

#if DEBUG
/// Exercise only the visible, in-process responder in a CI build. No event enters
/// the application or system event queue. No fake measurements or responses are saved.
@MainActor
enum PhysicalCaptureSupport {
    static let showKeyboardRequest = Notification.Name("MacCheck.Debug.ShowKeyboard")

    static func showKeyboard() {
        guard ProcessInfo.processInfo.environment["CI"] == "true" else { return }
        NotificationCenter.default.post(name: showKeyboardRequest, object: nil)
    }

    static func checkKeyResponses(in root: NSView) -> Bool {
        func findKeyTarget(_ view: NSView) -> KeyTarget? {
            if let target = view as? KeyTarget { return target }
            for child in view.subviews {
                if let target = findKeyTarget(child) { return target }
            }
            return nil
        }
        guard ProcessInfo.processInfo.environment["CI"] == "true",
              let target = findKeyTarget(root), let session = target.session,
              let window = target.window, window.isKeyWindow, session.seen.isEmpty else { return false }

        func event(_ code: UInt16, _ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                             context: nil, characters: "", charactersIgnoringModifiers: "",
                             isARepeat: false, keyCode: code)
        }

        guard let q = event(12, .keyDown), let up = event(12, .keyUp),
              let f1 = event(122, .keyDown), let escape = event(53, .keyDown) else { return false }
        defer {
            target.stop()
            session.clear()
        }
        target.keyDown(with: q)
        guard session.seen.isEmpty else { return false }
        target.start()
        guard window.firstResponder === target, session.active else { return false }
        target.keyDown(with: q)
        guard session.seen == [12], session.down == [12] else { return false }
        target.keyUp(with: up)
        guard session.down.isEmpty, session.seen == [12] else { return false }
        target.keyDown(with: f1)
        target.keyDown(with: escape)
        guard !session.active, session.seen == [12, 122, 53] else { return false }
        session.clear()
        target.keyDown(with: q)
        return session.seen.isEmpty
    }
}
#endif

private struct KeyRow: View {
    let keys: [KeyPosition]
    let seen: Set<UInt16>
    let down: Set<UInt16>

    var body: some View {
        GeometryReader { geometry in
            let units = keys.reduce(CGFloat(0)) { $0 + $1.units }
            let width = max(0, geometry.size.width - 4 * CGFloat(keys.count - 1)) / units
            HStack(spacing: 4) {
                ForEach(keys) { key in
                    let pressed = seen.contains(key.id)
                    let held = down.contains(key.id)
                    Text(key.name)
                        .font(.system(size: 11, weight: pressed ? .bold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: width * key.units, height: 24)
                        .foregroundColor(pressed ? .primary : .secondary)
                        .background(pressed ? Color.inspection.opacity(held ? 0.55 : 0.22) : Color(nsColor: .controlBackgroundColor),
                                    in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4)
                            .stroke(pressed ? Color.inspection : Color.primary.opacity(0.1), lineWidth: held ? 2 : 1))
                        .accessibilityLabel("\(key.name) \(held ? "down" : pressed ? "registered" : "untested")")
                }
            }
        }
        .frame(height: 24)
    }
}

struct PhysicalTrackpadTool: View {
    @State private var observed = Set<PadAction>()
    @State private var resetToken = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Gesture pad", systemImage: "hand.draw").font(.headline)
                Spacer()
                Button("Clear") {
                    observed.removeAll()
                    resetToken = UUID()
                }
            }
            Text("Click and drag across this pad, then try each gesture. A check means macOS delivered an event. You judge how it feels.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            PadReceiver { action in observed.insert(action) }
                .id(resetToken)
                .frame(maxWidth: .infinity)
                .frame(height: 167)
                .background(Color.primary.opacity(0.025))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .allowsHitTesting(false))
                .accessibilityLabel("Gesture pad")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 79), spacing: 8, alignment: .leading)], spacing: 8) {
                ForEach(PadAction.allCases, id: \.self) { action in
                    let seen = observed.contains(action)
                    Label(action.rawValue, systemImage: seen ? "checkmark.circle.fill" : "circle")
                        .font(.caption.weight(.medium))
                        .foregroundColor(seen ? .inspection : .secondary)
                        .accessibilityValue(seen ? "Registered" : "No event")
                }
            }
        }
    }
}

private enum PadAction: String, CaseIterable {
    case click = "Click", secondary = "Secondary", drag = "Drag", horizontal = "Scroll ↔"
    case vertical = "Scroll ↕", pinch = "Pinch", rotate = "Rotate", force = "Force"
}

private struct PadReceiver: NSViewRepresentable {
    let onAction: (PadAction) -> Void

    func makeNSView(context: Context) -> PadTarget {
        let view = PadTarget()
        view.onAction = onAction
        view.pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryDeepClick)
        return view
    }

    func updateNSView(_ nsView: PadTarget, context: Context) { nsView.onAction = onAction }
}

private final class PadTarget: NSView {
    var onAction: ((PadAction) -> Void)?
    private var points: [NSPoint] = []
    private var emitted: Set<PadAction> = []

    private func record(_ action: PadAction) {
        if emitted.insert(action).inserted { onAction?(action) }
    }

    override func mouseDown(with event: NSEvent) {
        record(.click)
        points = [convert(event.locationInWindow, from: nil)]
        needsDisplay = true
    }

    override func rightMouseDown(with event: NSEvent) { record(.secondary) }

    override func mouseDragged(with event: NSEvent) {
        record(.drag)
        if points.count >= 1_200 { points.removeFirst(300) }
        points.append(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        if event.scrollingDeltaX != 0 { record(.horizontal) }
        if event.scrollingDeltaY != 0 { record(.vertical) }
    }

    override func magnify(with event: NSEvent) {
        if event.magnification != 0 { record(.pinch) }
    }

    override func rotate(with event: NSEvent) {
        if event.rotation != 0 { record(.rotate) }
    }

    override func pressureChange(with event: NSEvent) {
        if event.stage >= 2 { record(.force) }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondaryLabelColor.withAlphaComponent(0.12).setFill()
        for x in stride(from: CGFloat(12), to: bounds.width, by: 16) {
            for y in stride(from: CGFloat(12), to: bounds.height, by: 16) {
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 2, height: 2)).fill()
            }
        }
        guard let first = points.first, let last = points.last else { return }
        let trace = NSBezierPath()
        trace.move(to: first)
        for point in points.dropFirst() { trace.line(to: point) }
        trace.lineWidth = 2
        trace.lineJoinStyle = .round
        NSColor.systemTeal.setStroke()
        trace.stroke()
        NSColor.systemTeal.setFill()
        NSBezierPath(ovalIn: NSRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)).fill()
    }
}
