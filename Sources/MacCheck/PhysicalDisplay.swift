import SwiftUI
import AppKit

struct PhysicalDisplayTool: View {
    @StateObject private var presenter = PanelPresenter()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Full-screen panel test", systemImage: "display").font(.headline)
            Text("Move this window to the display you want to test. Pick a swatch, then click or use ← and → to change patterns. Press Esc or right-click to close.")
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                ForEach(PanelPattern.staticTests, id: \.self) { pattern in
                    Button {
                        presenter.open(pattern)
                    } label: {
                        VStack(spacing: 5) {
                            Group {
                                if let fill = pattern.fill {
                                    Color(nsColor: fill)
                                } else {
                                    LinearGradient(colors: [.black, .white], startPoint: .leading, endPoint: .trailing)
                                }
                            }
                            .frame(height: 33)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.18)))
                            Text(pattern.rawValue).font(.caption)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show \(pattern.rawValue) full screen")
                }
            }
            Button {
                presenter.open(.motion)
            } label: {
                Label("Start moving pattern · 30 s", systemImage: "play.circle")
            }
            .help("Press Escape to stop. This pattern is separate from the static colors.")
        }
        .onDisappear { presenter.dismiss() }
    }
}

private enum PanelPattern: String, CaseIterable {
    case white = "White", black = "Black", red = "Red", green = "Green", blue = "Blue"
    case gray = "Gray", gradient = "Gradient", motion = "Motion"
    static let staticTests = allCases.filter { $0 != .motion }

    var fill: NSColor? {
        switch self {
        case .white: return .white
        case .black: return .black
        case .red: return NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        case .green: return NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
        case .blue: return NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        case .gray: return NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        default: return nil
        }
    }
}

@MainActor
private final class PanelPresenter: NSObject, ObservableObject, NSWindowDelegate {
    private var panel: NSWindow?

    func open(_ pattern: PanelPattern) {
        dismiss()
        guard let screen = NSApp.keyWindow?.screen ?? NSScreen.main else { return }
        let window = TestPanelWindow(contentRect: screen.frame, styleMask: .borderless,
                                     backing: .buffered, defer: false)
        let surface = TestPanelSurface(frame: NSRect(origin: .zero, size: screen.frame.size))
        panel = window
        window.title = "Display test"
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.delegate = self
        window.level = .statusBar
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.contentView = surface
        window.setFrame(screen.frame, display: true)
        surface.closePanel = { [weak self] in self?.dismiss() }
        surface.show(pattern)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(surface)
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    func dismiss() {
        guard let window = panel else { return }
        (window.contentView as? TestPanelSurface)?.stopMotion()
        panel = nil
        window.delegate = nil
        window.close()
        NSCursor.setHiddenUntilMouseMoves(false)
    }

    func windowDidResignKey(_ notification: Notification) { dismiss() }
    func windowWillClose(_ notification: Notification) {
        (panel?.contentView as? TestPanelSurface)?.stopMotion()
        panel = nil
        NSCursor.setHiddenUntilMouseMoves(false)
    }
}

private final class TestPanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class TestPanelSurface: NSView {
    var closePanel: (() -> Void)?
    private var pattern = PanelPattern.white
    private var started = ProcessInfo.processInfo.systemUptime
    private var timer: Timer?
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    func show(_ value: PanelPattern) {
        stopMotion()
        pattern = value
        setAccessibilityLabel("\(value.rawValue) display test. Press Escape to close.")
        needsDisplay = true
        if value == .motion {
            started = ProcessInfo.processInfo.systemUptime
            let clock = Timer(timeInterval: 1.0 / 30, target: self, selector: #selector(tick(_:)), userInfo: nil, repeats: true)
            timer = clock
            RunLoop.main.add(clock, forMode: .common)
        }
    }

    @objc private func tick(_ timer: Timer) {
        if ProcessInfo.processInfo.systemUptime - started >= 30 {
            closePanel?()
        } else {
            needsDisplay = true
        }
    }

    func stopMotion() {
        timer?.invalidate()
        timer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopMotion() }
    }

    private func step(_ delta: Int) {
        let list = PanelPattern.staticTests
        let index = list.firstIndex(of: pattern) ?? (delta > 0 ? -1 : 0)
        show(list[(index + delta + list.count) % list.count])
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    override func keyDown(with event: NSEvent) {
        guard !event.isARepeat else { return }
        switch event.keyCode {
        case 53: closePanel?()
        case 123, 126: step(-1)
        case 36, 49, 124, 125: step(1)
        default: super.keyDown(with: event)
        }
    }

    override func mouseDown(with event: NSEvent) { step(1) }
    override func rightMouseDown(with event: NSEvent) { closePanel?() }
    override func cancelOperation(_ sender: Any?) { closePanel?() }

    override func draw(_ dirtyRect: NSRect) {
        if let fill = pattern.fill {
            fill.setFill()
            NSBezierPath(rect: bounds).fill()
        } else if pattern == .gradient {
            NSGradient(starting: .black, ending: .white)?.draw(in: bounds, angle: 0)
        } else {
            drawMotion()
        }
    }

    // Deliberately no strobe or automatic color changes. These paths are created only
    // after the operator explicitly chooses the separate motion test.
    private func drawMotion() {
        NSColor(white: 0.11, alpha: 1).setFill()
        NSBezierPath(rect: bounds).fill()
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        let stroke = 1 / max(1, window?.backingScaleFactor ?? 1)
        let row = bounds.height / 4
        for (i, color) in [NSColor.systemTeal, .systemOrange, .systemBlue].enumerated() {
            let y = row * CGFloat(i + 1)
            let radius = row * 0.26
            let progress = CGFloat(0.5 + 0.42 * sin(elapsed * (0.95 + 0.23 * Double(i))))
            let center = radius + progress * (bounds.width - 2 * radius)
            color.withAlphaComponent(0.22).setFill()
            NSBezierPath(rect: NSRect(x: 0, y: y - stroke, width: bounds.width, height: 2 * stroke)).fill()
            color.setStroke()
            for ring in 1...5 {
                let size = radius * CGFloat(ring) / 5
                let path = NSBezierPath(ovalIn: NSRect(x: center - size, y: y - size, width: 2 * size, height: 2 * size))
                path.lineWidth = CGFloat(ring) * 0.7
                path.stroke()
            }
        }
    }
}
