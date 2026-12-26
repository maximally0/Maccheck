import AppKit
import SwiftUI
import AVFoundation
import AudioToolbox
import CoreMedia
import MacCheckCore

struct PhysicalMediaTool: View {
    @StateObject private var test = MediaTest()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sound and camera", systemImage: "speaker.wave.2").font(.headline)
            Text("Start at low volume. Select the Mac’s own speakers and microphone in System Settings → Sound. Ask permission before using the camera or microphone.")
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button { test.play(.left) } label: { Label("Left", systemImage: "speaker.wave.1") }
                Button { test.play(.right) } label: { Label("Right", systemImage: "speaker.wave.1") }
                Divider().frame(height: 18)
                Button { test.request(.microphone) } label: { Label("Mic level", systemImage: "mic") }
                Button { test.request(.camera) } label: { Label("Camera", systemImage: "video") }
                Spacer()
                Button("Stop") { test.stop() }.disabled(!test.inProgress)
            }
            if let preview = test.preview {
                CameraHost(preview: preview)
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .accessibilityLabel("Live built-in camera preview")
            }
            if test.showMeter {
                ProgressView(value: test.level, total: 1)
                    .tint(.teal)
                    .accessibilityLabel("Live microphone level")
            }
            Text(test.message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Tests stop after 20 seconds or when you leave. No audio, photos or video are saved. macOS remembers permission choices in Privacy & Security.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear { test.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            // The authorization prompt can briefly put another app in front.
            if test.isOutputActive { test.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { _ in
            test.stop()
        }
    }
}

private enum MediaKind {
    case microphone, camera
    var mediaType: AVMediaType { self == .camera ? .video : .audio }
    var name: String { self == .camera ? "Camera" : "Microphone" }
}

@MainActor
private final class MediaTest: ObservableObject {
    static let idle = "Choose a one-second speaker sweep or start a local camera or microphone test."

    @Published var message = MediaTest.idle
    @Published var showMeter = false
    @Published var level = 0.0
    @Published var preview: AVCaptureVideoPreviewLayer?
    @Published var inProgress = false

    private var player: AVAudioPlayer?
    private var pipeline: TestCapture?
    private var requestID = UUID()
    private var timeout: DispatchWorkItem?
    var isOutputActive: Bool { pipeline != nil || player != nil }

    func play(_ channel: SpeakerChannel) {
        stop()
        do {
            let player = try AVAudioPlayer(data: channel.wave(), fileTypeHint: AVFileType.wav.rawValue)
            guard player.play() else {
                message = "No output. Check the selected sound device."
                return
            }
            self.player = player
            inProgress = true
            message = "Playing the \(channel.rawValue) channel on the current output."
            scheduleStop(after: 1.1)
        } catch {
            message = "Audio playback could not start. Check Sound settings."
        }
    }

    func request(_ kind: MediaKind) {
        stop()
        let key = "NS\(kind.name)UsageDescription"
        guard let usage = Bundle.main.object(forInfoDictionaryKey: key) as? String, !usage.isEmpty else {
            message = "Use the packaged MacCheck app for \(kind.name.lowercased()) access."
            return
        }
        let id = requestID
        inProgress = true
        message = "Waiting for \(kind.name.lowercased()) permission…"
        AVCaptureDevice.requestAccess(for: kind.mediaType) { [weak self] allowed in
            DispatchQueue.main.async {
                guard let self, self.requestID == id else { return }
                guard allowed else {
                    self.stop()
                    self.message = "\(kind.name) access is unavailable. Skip this check or ask the owner to review Privacy & Security."
                    return
                }
                guard NSApp.isActive, NSApp.keyWindow != nil else {
                    self.stop()
                    self.message = "Return to MacCheck and press the test button again."
                    return
                }
                self.begin(kind, id: id)
            }
        }
    }

    private func begin(_ kind: MediaKind, id: UUID) {
        let pipeline = TestCapture(kind: kind)
        self.pipeline = pipeline
        if kind == .camera {
            // Attach the preview connection before the session's serial queue starts.
            let layer = AVCaptureVideoPreviewLayer(session: pipeline.session)
            layer.videoGravity = .resizeAspect
            preview = layer
        }
        message = "Starting \(kind.name.lowercased())…"
        scheduleStop(after: 20)
        pipeline.start { [weak self] update in
            DispatchQueue.main.async {
                guard let self, self.requestID == id else { return }
                switch update {
                case .started:
                    self.message = kind == .camera ? "Live preview. Check the image and motion." : "Waiting for a microphone signal. Mark inconclusive if metering stays unavailable."
                case let .level(value):
                    if !self.showMeter {
                        self.showMeter = true
                        self.message = "Speak briefly. Watch the input level change."
                    }
                    self.level = value
                case .unavailable:
                    self.stop()
                    self.message = "\(kind.name) could not start. Check for missing hardware, restrictions or another app using it."
                }
            }
        }
    }

    private func scheduleStop(after seconds: TimeInterval) {
        let id = requestID
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.requestID == id else { return }
            self.stop()
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func stop() {
        requestID = UUID()
        timeout?.cancel()
        timeout = nil
        player?.stop()
        player = nil
        pipeline?.stop()
        pipeline = nil
        preview = nil
        showMeter = false
        inProgress = false
        level = 0
        message = Self.idle
    }
}

/// All session configuration and blocking AVFoundation calls run on one background queue.
/// Delegate callbacks reduce audio to a scalar. There is no file output or recording sink.
private final class TestCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    enum Update {
        case started, unavailable
        case level(Double)
    }

    let session = AVCaptureSession()
    private let kind: MediaKind
    private let queue = DispatchQueue(label: "MacCheck.localMediaTest", qos: .userInitiated)
    private let cancelled = Cancellation()
    private var update: ((Update) -> Void)?
    private var lastReading: TimeInterval = 0
    private var output: AVCaptureAudioDataOutput?

    init(kind: MediaKind) { self.kind = kind }

    func start(_ report: @escaping (Update) -> Void) {
        queue.async { [self] in
            guard !cancelled.requested else { return }
            update = report
            let source: AVCaptureDevice?
            if kind == .camera {
                source = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
            } else {
                source = AVCaptureDevice.default(for: .audio)
            }
            guard let source, let input = try? AVCaptureDeviceInput(device: source),
                  session.canAddInput(input) else {
                report(.unavailable)
                return
            }
            session.beginConfiguration()
            session.addInput(input)
            if kind == .microphone {
                let output = AVCaptureAudioDataOutput()
                guard session.canAddOutput(output) else {
                    session.commitConfiguration()
                    report(.unavailable)
                    return
                }
                output.setSampleBufferDelegate(self, queue: queue)
                session.addOutput(output)
                self.output = output
            } else if session.canSetSessionPreset(.medium) {
                session.sessionPreset = .medium
            }
            session.commitConfiguration()
            guard !cancelled.requested else { return }
            session.startRunning()
            report(session.isRunning ? .started : .unavailable)
        }
    }

    func stop() {
        cancelled.cancel()
        queue.async { [self] in
            update = nil
            output?.setSampleBufferDelegate(nil, queue: nil)
            if session.isRunning { session.stopRunning() }
            for source in session.inputs { session.removeInput(source) }
            for sink in session.outputs { session.removeOutput(sink) }
            output = nil
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastReading >= 0.07, !cancelled.requested else { return }
        lastReading = now
        // Native PCM is usual on a Mac. Some capture routes only expose channel metadata.
        if let level = Self.pcmActivity(sampleBuffer) {
            update?(.level(level))
        } else if let decibels = connection.audioChannels.map(\.averagePowerLevel).max(),
                  let level = MicrophoneMeter.level(decibels: Double(decibels)) {
            update?(.level(level))
        }
    }

    private static func pcmActivity(_ sample: CMSampleBuffer) -> Double? {
        guard let format = sample.formatDescription,
              let description = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              description.mFormatID == kAudioFormatLinearPCM,
              description.mFormatFlags & kAudioFormatFlagIsBigEndian == 0 else { return nil }
        let encoding: MicrophoneMeter.Encoding
        if description.mFormatFlags & kAudioFormatFlagIsFloat != 0, description.mBitsPerChannel == 32 {
            encoding = .float32
        } else if description.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0 {
            switch description.mBitsPerChannel {
            case 16: encoding = .signed16
            case 24: encoding = .signed24
            case 32: encoding = .signed32
            default: return nil
            }
        } else {
            return nil
        }
        let planar = description.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let channels = planar ? 1 : Int(description.mChannelsPerFrame)
        guard channels > 0, Int(description.mBytesPerFrame) == channels * encoding.width else { return nil }
        return try? sample.withAudioBufferList { buffers, _ -> Double? in
            var peak: Double?
            for buffer in buffers.prefix(8) {
                guard let data = buffer.mData else { continue }
                let bytes = UnsafeRawBufferPointer(start: data, count: Int(buffer.mDataByteSize))
                if let value = MicrophoneMeter.level(bytes, encoding: encoding) {
                    peak = max(peak ?? 0, value)
                }
            }
            return peak
        }
    }
}

private struct CameraHost: NSViewRepresentable {
    let preview: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let base = view.layer, preview.superlayer !== base else { return }
        base.sublayers?.forEach { $0.removeFromSuperlayer() }
        preview.frame = base.bounds
        preview.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        base.addSublayer(preview)
    }
}
