import SwiftUI
import AppKit

struct PhysicalKeyboardTool: View {
    @StateObject private var session = KeySession()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Keyboard map", systemImage: "keyboard").font(.headline)
                Spacer()
                Text("\(session.seen.count) distinct keys")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button("Clear") { session.seen.removeAll() }
                    .disabled(session.seen.isEmpty)
                Button(session.active ? "Stop" : "Test keys") { session.toggle() }
                    .buttonStyle(.borderedProminent)
            }

            Text(session.active
                 ? "Tap one key at a time. Press Esc to finish. Avoid typing passwords or shortcuts."
                 : "Click the map to start. Highlights show physical key positions while this view has focus.")
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                ForEach(KeyLayout.rows.indices, id: \.self) { i in
                    KeyRow(keys: KeyLayout.rows[i], seen: session.seen)
                }
            }
            .padding(7)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(session.active ? Color.accentColor : Color.secondary.opacity(0.15), lineWidth: 2))
            .overlay(KeyReceiver(session: session))

            Text("US layout reference. Some keys differ by region. Extra key codes count even when absent on this map. macOS can reserve function keys and shortcuts. No text, key order or key map is saved.")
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
    @Published var active = false
    weak var target: KeyTarget?

    func toggle() {
        if active { stop() } else { target?.start() }
    }

    func stop() { target?.stop() }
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
            NotificationCenter.default.addObserver(self, selector: #selector(stop),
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

    @objc func stop() {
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
        session?.active = false
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard armed, window?.isKeyWindow == true else { return }
        session?.seen.insert(event.keyCode)
        if event.keyCode == 53 { stop() }
    }

    override func flagsChanged(with event: NSEvent) {
        guard armed, window?.isKeyWindow == true else { return }
        session?.seen.insert(event.keyCode)
    }
}

private struct DiagramKey: Identifiable {
    let id: UInt16
    let name: String
    let units: CGFloat
    init(_ id: UInt16, _ name: String, _ units: CGFloat = 1) {
        self.id = id
        self.name = name
        self.units = units
    }
}

private enum KeyLayout {
    // macOS virtual key codes for an ANSI reference keyboard. Touch ID and power
    // are managed by the OS. Neither appears as a required key on this diagram.
    static let rows: [[DiagramKey]] = [
        [
            .init(53,"esc",1.3), .init(122,"F1"), .init(120,"F2"), .init(99,"F3"), .init(118,"F4"),
            .init(96,"F5"), .init(97,"F6"), .init(98,"F7"), .init(100,"F8"), .init(101,"F9"),
            .init(109,"F10"), .init(103,"F11"), .init(111,"F12")
        ],
        [
            .init(50,"~"), .init(18,"1"), .init(19,"2"), .init(20,"3"), .init(21,"4"), .init(23,"5"),
            .init(22,"6"), .init(26,"7"), .init(28,"8"), .init(25,"9"), .init(29,"0"), .init(27,"−"),
            .init(24,"="), .init(51,"delete",1.7)
        ],
        [
            .init(48,"tab",1.45), .init(12,"Q"), .init(13,"W"), .init(14,"E"), .init(15,"R"), .init(17,"T"),
            .init(16,"Y"), .init(32,"U"), .init(34,"I"), .init(31,"O"), .init(35,"P"), .init(33,"["),
            .init(30,"]"), .init(42,"\\",1.25)
        ],
        [
            .init(57,"caps",1.85), .init(0,"A"), .init(1,"S"), .init(2,"D"), .init(3,"F"), .init(5,"G"),
            .init(4,"H"), .init(38,"J"), .init(40,"K"), .init(37,"L"), .init(41,";"), .init(39,"'"),
            .init(36,"return",1.85)
        ],
        [
            .init(56,"shift",2.35), .init(6,"Z"), .init(7,"X"), .init(8,"C"), .init(9,"V"), .init(11,"B"),
            .init(45,"N"), .init(46,"M"), .init(43,","), .init(47,"."), .init(44,"/"), .init(60,"shift",2.35)
        ],
        [
            .init(63,"fn"), .init(59,"⌃"), .init(58,"⌥"), .init(55,"⌘",1.25), .init(49,"space",5.2),
            .init(54,"⌘",1.25), .init(61,"⌥"), .init(123,"←"), .init(126,"↑"), .init(125,"↓"), .init(124,"→")
        ]
    ]
}

private struct KeyRow: View {
    let keys: [DiagramKey]
    let seen: Set<UInt16>

    var body: some View {
        GeometryReader { geometry in
            let units = keys.reduce(CGFloat(0)) { $0 + $1.units }
            let width = max(0, geometry.size.width - 4 * CGFloat(keys.count - 1)) / units
            HStack(spacing: 4) {
                ForEach(keys) { key in
                    let pressed = seen.contains(key.id)
                    Text(key.name)
                        .font(.system(size: 11, weight: pressed ? .bold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: width * key.units, height: 24)
                        .foregroundColor(pressed ? .primary : .secondary)
                        .background(pressed ? Color.accentColor.opacity(0.25) : Color(nsColor: .controlBackgroundColor),
                                    in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4)
                            .stroke(pressed ? Color.accentColor : Color.primary.opacity(0.1)))
                        .accessibilityLabel("\(key.name) \(pressed ? "registered" : "untested")")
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
                        .foregroundColor(seen ? .accentColor : .secondary)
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
