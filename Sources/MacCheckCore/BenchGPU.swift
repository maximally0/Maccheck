import Foundation
import CoreFoundation

/// Scalar references for validating output from two independent Metal pipelines.
/// Keep these in sync with the shader and the tests when the benchmark version changes.
enum BenchGPUReference {
    static let computeCount = 262_144
    static let computeRounds = 128
    static let side = 1_024

    static func utilization(_ input: Any?) -> Double? {
        guard let value = input as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
              (0...100).contains(value.doubleValue) else { return nil }
        return value.doubleValue
    }

    static func word(index: Int, salt: UInt32) -> UInt32 {
        var value = UInt32(index & 255) &+ salt
        for _ in 0..<computeRounds {
            value = value &* 1_664_525 &+ 1_013_904_223
            value ^= value >> 16
            value = (value << 5) | (value >> 27)
        }
        return value
    }

    static func pixel(index: Int, salt: UInt32) -> UInt32 {
        let x = UInt32(index % side)
        let y = UInt32(index / side)
        let r: UInt32 = ((x >> 4) ^ (y >> 4) ^ salt) & 1
        let g: UInt32 = ((x >> 1) ^ y ^ (salt >> 2)) & 1
        let b: UInt32 = (x &+ y &+ salt) & 1
        return 0xff00_0000 | (r * 255) | (g * 0xff00) | (b * 0xff0000)
    }
}

#if os(macOS)
import Metal
import IOKit

/// Isolated, offscreen GPU tests. All commands use short batches with a bounded wait.
final class BenchGPU {
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    kernel void mixWords(device uint *out [[buffer(0)]],
                         constant uint &salt [[buffer(1)]],
                         uint index [[thread_position_in_grid]]) {
        uint v = (index & 255u) + salt;
        for (uint i = 0; i < 128; ++i) {
            v = v * 1664525u + 1013904223u;
            v ^= v >> 16u;
            v = (v << 5u) | (v >> 27u);
        }
        out[index] = v;
    }

    vertex float4 triangle(uint index [[vertex_id]]) {
        const float2 p[3] = {float2(-1, -1), float2(3, -1), float2(-1, 3)};
        return float4(p[index], 0, 1);
    }

    fragment float4 inspectPixels(float4 position [[position]],
                                  constant uint &salt [[buffer(0)]]) {
        uint x = uint(position.x), y = uint(position.y);
        uint r = ((x >> 4u) ^ (y >> 4u) ^ salt) & 1u;
        uint g = ((x >> 1u) ^ y ^ (salt >> 2u)) & 1u;
        uint b = (x + y + salt) & 1u;
        return float4(float(r), float(g), float(b), 1);
    }
    """

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let computeState: MTLComputePipelineState
    private let renderState: MTLRenderPipelineState
    private let texture: MTLTexture
    private let output: MTLBuffer
    private let side = BenchGPUReference.side
    private var accelerator: io_service_t = 0

    private init(device: MTLDevice) throws {
        self.device = device
        let library = try device.makeLibrary(source: Self.shader, options: nil)
        guard let mix = library.makeFunction(name: "mixWords"),
              let vertex = library.makeFunction(name: "triangle"),
              let fragment = library.makeFunction(name: "inspectPixels"),
              let queue = device.makeCommandQueue() else {
            throw BenchStop.unsupported("Metal command queue or shader functions unavailable.")
        }
        self.queue = queue
        computeState = try device.makeComputePipelineState(function: mix)

        let pipeline = MTLRenderPipelineDescriptor()
        pipeline.vertexFunction = vertex
        pipeline.fragmentFunction = fragment
        pipeline.colorAttachments[0].pixelFormat = .rgba8Unorm
        renderState = try device.makeRenderPipelineState(descriptor: pipeline)

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                                                            width: side, height: side, mipmapped: false)
        desc.usage = [.renderTarget]
        desc.storageMode = .private
        guard let target = device.makeTexture(descriptor: desc),
              let buffer = device.makeBuffer(length: side * side * 4, options: .storageModeShared) else {
            throw BenchStop.inconclusive("Not enough graphics memory to allocate a small test target.")
        }
        texture = target
        output = buffer
        if let match = IORegistryEntryIDMatching(device.registryID) {
            accelerator = IOServiceGetMatchingService(kIOMainPortDefault, match)
        }
    }

    deinit {
        if accelerator != 0 { IOObjectRelease(accelerator) }
    }

    /// The driver counter is optional. Never substitute command time or a different GPU.
    private func utilization() -> Double? {
        guard accelerator != 0,
              let stats = IORegistryEntryCreateCFProperty(accelerator, "PerformanceStatistics" as CFString,
                                                          kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
        else { return nil }
        return BenchGPUReference.utilization(stats["Device Utilization %"])
    }

    static func run(_ session: BenchSession, seconds: Double? = nil) throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw BenchStop.unsupported("No default Metal device. Run in a local macOS session with a supported GPU.")
        }
        let runner: BenchGPU
        do {
            runner = try BenchGPU(device: device)
        } catch let reason as BenchStop {
            throw reason
        } catch {
            throw BenchStop.inconclusive("Metal could not prepare the test shaders. Check the OS and GPU support.")
        }
        let name = ProbeValue.token(device.name, #"(?:Apple [MA]\d{1,3}(?: Pro| Max| Ultra| Extreme| Fusion)?|(?:Intel|AMD|NVIDIA|ATI) [a-zA-Z0-9 ()@.+\-]{2,100})"#)
        session.selectedGPU = name
        session.findings.append(Finding("gpu.device", .gpu, "Metal device", name ?? "Default Metal GPU",
                                        detail: "Default device only. On dual-GPU Macs the other device is untested.",
                                        source: "Metal"))
        let total = seconds ?? Check.gpu.estimate(session.context.mode)
        var usage = [Double]()
        try runner.phase(session, render: false, seconds: total / 2, usage: &usage)
        try runner.phase(session, render: true, seconds: total / 2, usage: &usage)
        let mean = usage.isEmpty ? "Unavailable" : BenchFormat.number(usage.reduce(0, +) / Double(usage.count)) + "% mean"
        session.findings.append(Finding("gpu.utilization", .gpu, "GPU utilization", mean,
                                        status: usage.isEmpty ? .unsupported : .info,
                                        detail: "Driver-dependent whole-device telemetry sampled between runs.",
                                        source: "IOKit PerformanceStatistics", confidence: .low, samples: usage))
        session.findings.append(Finding("gpu.validation", .gpu, "GPU output verification", "Compute and texture samples matched",
                                        status: .passed, detail: "Offscreen results only. Check for visible artifacts on the display separately.",
                                        source: session.source))
    }

    private func phase(_ session: BenchSession, render: Bool, seconds: Double, usage: inout [Double]) throws {
        let unit = render ? "frames/s" : "M lane-iterations/s"
        let title = render ? "Offscreen rendering" : "Metal compute"
        let id = render ? "gpu.render" : "gpu.compute"
        let start = BenchClock.seconds
        let end = start + seconds
        var samples = [Double]()
        defer { session.partial(id, title, unit, samples) }
        var gpuTime = 0.0
        var timedCommands = 0
        var salt: UInt32 = 1
        repeat {
            try session.poll()
            let window = BenchClock.seconds
            let windowEnd = min(window + 1, end)
            var count = 0
            repeat {
                try session.poll()
                let time = try autoreleasepool { () throws -> Double? in
                    let time = try dispatch(session, render: render, salt: salt)
                    try verify(render: render, salt: salt, full: count == 0)
                    return time
                }
                if let time { gpuTime += time; timedCommands += 1 }
                count += 1
                salt &+= 1
                let portion = min(1, (BenchClock.seconds - start) / seconds)
                session.progress((render ? 0.5 : 0) + portion / 2, title)
            } while BenchClock.seconds < windowEnd
            let elapsed = BenchClock.seconds - window
            let work = render ? 1.0 : Double(BenchGPUReference.computeCount * BenchGPUReference.computeRounds) / 1_000_000
            if elapsed > 0, elapsed >= 0.5 || samples.isEmpty {
                samples.append(Double(count) * work / elapsed)
                session.sample(title, Double(count) * work / elapsed, unit)
            }
            if let load = utilization() { usage.append(load) }
        } while BenchClock.seconds < end

        let test = render ? "1024 × 1024 RGBA8 triangle, readback and verification." :
            "262,144 lanes × 128 integer rounds, including dispatch and validation."
        try session.metric(id, title, unit, samples, method: test + " End-to-end rate.")
        if timedCommands > 0 {
            let average = gpuTime * 1_000 / Double(timedCommands)
            session.findings.append(Finding("\(id).time", .gpu, "\(title) GPU time",
                                            "\(BenchFormat.number(average, 3)) ms/command",
                                            detail: "Mean over \(timedCommands) timestamped command buffers. Includes any blit.",
                                            source: "Metal command timestamps"))
        }
    }

    private func dispatch(_ session: BenchSession, render: Bool, salt: UInt32) throws -> Double? {
        guard let buffer = queue.makeCommandBuffer() else {
            throw BenchStop.inconclusive("Metal command buffer unavailable.")
        }
        var seed = salt
        if render {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = texture
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
                throw BenchStop.inconclusive("Metal render encoder unavailable.")
            }
            encoder.setRenderPipelineState(renderState)
            encoder.setFragmentBytes(&seed, length: MemoryLayout<UInt32>.size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            guard let blit = buffer.makeBlitCommandEncoder() else {
                throw BenchStop.inconclusive("Metal texture readback unavailable.")
            }
            blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                      sourceSize: MTLSize(width: side, height: side, depth: 1), to: output, destinationOffset: 0,
                      destinationBytesPerRow: side * 4, destinationBytesPerImage: side * side * 4)
            blit.endEncoding()
        } else {
            guard let encoder = buffer.makeComputeCommandEncoder() else {
                throw BenchStop.inconclusive("Metal compute encoder unavailable.")
            }
            encoder.setComputePipelineState(computeState)
            encoder.setBuffer(output, offset: 0, index: 0)
            encoder.setBytes(&seed, length: MemoryLayout<UInt32>.size, index: 1)
            let width = computeState.threadExecutionWidth
            guard width > 0, width <= computeState.maxTotalThreadsPerThreadgroup,
                  BenchGPUReference.computeCount % width == 0 else {
                encoder.endEncoding()
                throw BenchStop.unsupported("Unsupported Metal execution width.")
            }
            encoder.dispatchThreadgroups(MTLSize(width: BenchGPUReference.computeCount / width, height: 1, depth: 1),
                                         threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
            encoder.endEncoding()
        }
        let complete = DispatchSemaphore(value: 0)
        buffer.addCompletedHandler { _ in complete.signal() }
        buffer.commit()
        let timeout = BenchClock.seconds + 5
        while complete.wait(timeout: .now() + .milliseconds(100)) == .timedOut {
            if BenchClock.seconds >= timeout { throw BenchStop.safety("Metal did not complete a small command in five seconds.") }
            try session.poll()
        }
        guard buffer.status == .completed else {
            throw BenchStop.safety("Metal reported an execution error. Restart and retest before drawing conclusions.")
        }
        let time = buffer.gpuEndTime - buffer.gpuStartTime
        return buffer.gpuStartTime > 0 && time > 0 && time.isFinite ? time : nil
    }

    /// Read all words once per sampling window and rotate sample positions for every other command.
    private func verify(render: Bool, salt: UInt32, full: Bool) throws {
        let output = output.contents().assumingMemoryBound(to: UInt32.self)
        let count = render ? side * side : BenchGPUReference.computeCount
        let subject = render ? "Offscreen pixel readback" : "Metal compute"
        if full {
            let lookup = render ? [] : (0..<256).map { BenchGPUReference.word(index: $0, salt: salt) }
            for index in 0..<count {
                let expected = render ? BenchGPUReference.pixel(index: index, salt: salt) : lookup[index & 255]
                if output[index] != expected { throw BenchStop.mismatch(subject) }
            }
        } else {
            for sample in 0..<32 {
                let index = (Int(salt) * 389 + sample * 16_381) % count
                let expected = render ? BenchGPUReference.pixel(index: index, salt: salt) :
                    BenchGPUReference.word(index: index, salt: salt)
                if output[index] != expected { throw BenchStop.mismatch(subject) }
            }
        }
    }
}
#endif
