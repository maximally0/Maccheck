import Foundation
#if os(macOS)
import Darwin
#else
import Glibc
#endif

struct BenchFilePlan {
    static let block = 1_048_576
    static let page = 4_096
    let fileMiB: Int
    let randomOperations: Int
    let passes: Int

    init(extended: Bool, fileMiB: Int = 64, randomOperations: Int = 1_024) {
        self.fileMiB = min(64, max(1, fileMiB))
        self.randomOperations = min(1_024, self.fileMiB * (Self.block / Self.page), max(1, randomOperations))
        self.passes = extended ? 7 : 3
    }

    var fileSize: Int { fileMiB * Self.block }
    var pageCount: Int { fileSize / Self.page }
    var writeLimit: Int { passes * (fileSize + randomOperations * Self.page) }

    /// Draw without replacement. Reproducible layouts let us read back every page written.
    func pages(seed: UInt64) -> [Int] {
        var list = Array(0..<pageCount)
        var state = seed
        for i in 0..<randomOperations {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            let chosen = i + Int(state % UInt64(list.count - i))
            list.swapAt(i, chosen)
        }
        return Array(list.prefix(randomOperations))
    }
}

enum BenchStorage {
    static func run(_ session: BenchSession) throws {
        let directory = FileManager.default.temporaryDirectory
        #if os(macOS)
        let volume = try directory.resourceValues(forKeys: [.volumeIsInternalKey, .volumeIsLocalKey])
        guard volume.volumeIsInternal == true, volume.volumeIsLocal == true else {
            throw BenchStop.unsupported("Cannot confirm the temporary folder is on a local internal volume.")
        }
        #endif
        let attributes = try FileManager.default.attributesOfFileSystem(forPath: directory.path)
        guard let available = attributes[.systemFreeSize] as? NSNumber,
              available.uint64Value >= 2 * 1_073_741_824 else {
            throw BenchStop.inconclusive("At least 2 GiB of confirmed free space is needed for this test.")
        }

        try session.poll(force: true)
        let plan = BenchFilePlan(extended: session.extended)
        try withPrivateFile(in: directory) { fd in
            #if os(macOS)
            guard fcntl(fd, F_NOCACHE, 1) == 0 else {
                throw BenchStop.unsupported("This volume did not accept a request to bypass file caching.")
            }
            #endif
            try exercise(session, file: fd, plan: plan)
        }
    }

    /// A private, exclusive file is unlinked before its first write. Even a crash releases it.
    static func withPrivateFile(in directory: URL, body: (Int32) throws -> Void) throws {
        let path = directory.appendingPathComponent("maccheck-\(UUID().uuidString).tmp").path
        let fd = open(path, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
        guard fd >= 0 else { throw BenchStop.io("open", errno) }
        var closed = false
        defer { if !closed { _ = close(fd) } }
        if unlink(path) != 0 {
            let code = errno
            // No diagnostic data has been written. Only retry interruption of this exact call.
            if code != EINTR || unlink(path) != 0 { throw BenchStop.io("unlink", code) }
        }
        try body(fd)
        let result = close(fd)
        closed = true
        if result != 0 { throw BenchStop.io("close", errno) }
    }

    private static func alignedBlock() throws -> UnsafeMutableRawPointer {
        var pointer: UnsafeMutableRawPointer?
        guard posix_memalign(&pointer, 16_384, BenchFilePlan.block) == 0, let pointer else {
            throw BenchStop.inconclusive("Could not allocate a temporary file buffer.")
        }
        return pointer
    }

    /// File operations are single-queue, bounded to one 64 MiB extent, with no raw device access.
    static func exercise(_ session: BenchSession, file: Int32, plan: BenchFilePlan) throws {
        let source = try alignedBlock()
        defer { free(source) }
        let destination = try alignedBlock()
        defer { free(destination) }
        let block = BenchFilePlan.block
        let page = BenchFilePlan.page
        let pagesPerBlock = block / page
        var seqRead = [Double](), seqWrite = [Double]()
        var randRead = [Double](), randWrite = [Double]()
        var writeLatency = [Double](), readLatency = [Double]()
        var writeP95 = [Double](), readP95 = [Double]()
        var written = 0
        defer {
            // Write timings count only once their matching readback has passed.
            session.partial("storage.sequentialRead", "Sequential read", "MiB/s", seqRead)
            session.partial("storage.sequentialWrite", "Sequential write", "MiB/s", Array(seqWrite.prefix(seqRead.count)))
            session.partial("storage.randomRead", "Random read", "MiB/s", randRead)
            session.partial("storage.randomWrite", "Random write", "MiB/s", Array(randWrite.prefix(randRead.count)))
        }

        func progress(_ pass: Int, _ phase: Int, _ index: Int, _ count: Int, _ label: String) throws {
            try session.poll()
            let units = Double(pass * 4 + phase) + Double(index) / Double(count)
            session.progress(units / Double(plan.passes * 4), "\(label) · pass \(pass + 1) of \(plan.passes)")
        }

        func stamp(_ pass: Int, _ pageIndex: Int, random: Bool) -> UnsafeMutableRawPointer {
            let position = source.advanced(by: (pageIndex % pagesPerBlock) * page)
            let prefix: UInt64 = random ? 0xf00d_0000_0000_0000 : 0xbeef_0000_0000_0000
            let stamp = prefix | (UInt64(pass) << 32) | UInt64(pageIndex)
            position.storeBytes(of: stamp, as: UInt64.self)
            return position
        }

        func transfer(write: Bool, reference: UnsafeMutableRawPointer, offset: Int, bytes: Int) throws -> Double {
            guard offset >= 0, offset <= plan.fileSize - bytes, !write || written <= plan.writeLimit - bytes else {
                throw BenchStop.safety("The temporary file limit prevented this operation.")
            }
            let started = BenchClock.seconds
            let count = write ? pwrite(file, reference, bytes, off_t(offset)) : pread(file, destination, bytes, off_t(offset))
            let error = errno
            let elapsed = BenchClock.seconds - started
            guard count == bytes else {
                throw BenchStop.io(write ? "write" : "read", count == -1 ? error : EIO)
            }
            if write {
                written += count
            } else if memcmp(reference, destination, bytes) != 0 {
                throw BenchStop.mismatch("Temporary file readback")
            }
            return elapsed
        }

        func flush() throws -> Double {
            let start = BenchClock.seconds
            guard fsync(file) == 0 else { throw BenchStop.io("fsync", errno) }
            return BenchClock.seconds - start
        }

        func rate(_ bytes: Int, _ seconds: Double, _ label: String) throws -> Double {
            guard seconds > 0 else { throw BenchStop.inconclusive("Clock resolution insufficient for file timing.") }
            let value = Double(bytes) / seconds / Double(block)
            session.sample(label, value, "MiB/s")
            return value
        }

        for pass in 0..<plan.passes {
            // A distinct, non-zero buffer each pass plus an address tag in every 4 KiB page.
            var state = UInt64(pass + 1) &* 0x9e37_79b9_7f4a_7c15
            for i in stride(from: 0, to: block, by: 8) {
                state ^= state << 13
                state ^= state >> 7
                state ^= state << 17
                source.storeBytes(of: state, toByteOffset: i, as: UInt64.self)
            }

            var duration = 0.0
            for writing in [true, false] {
                let title = writing ? "Sequential write" : "Sequential read"
                duration = 0
                for index in 0..<plan.fileMiB {
                    try progress(pass, writing ? 0 : 1, index, plan.fileMiB, title)
                    for p in 0..<pagesPerBlock {
                        _ = stamp(pass, index * pagesPerBlock + p, random: false)
                    }
                    duration += try transfer(write: writing, reference: source, offset: index * block, bytes: block)
                }
                if writing {
                    duration += try flush()
                    seqWrite.append(try rate(plan.fileSize, duration, title))
                } else {
                    seqRead.append(try rate(plan.fileSize, duration, title))
                }
            }

            let pages = plan.pages(seed: 0x8142_aa91 &+ UInt64(pass))
            for writing in [true, false] {
                let title = writing ? "Random write" : "Random read"
                duration = 0
                for index in pages.indices {
                    if index % 16 == 0 { try progress(pass, writing ? 2 : 3, index, pages.count, title) }
                    let selected = pages[writing ? index : pages.count - 1 - index]
                    let reference = stamp(pass, selected, random: true)
                    let elapsed = try transfer(write: writing, reference: reference, offset: selected * page, bytes: page)
                    duration += elapsed
                    if writing { writeLatency.append(elapsed * 1_000) } else { readLatency.append(elapsed * 1_000) }
                }
                let current = (writing ? writeLatency : readLatency).suffix(pages.count).sorted()
                let p95 = current[Int(ceil(Double(current.count) * 0.95)) - 1]
                if writing {
                    duration += try flush()
                    randWrite.append(try rate(pages.count * page, duration, title))
                    writeP95.append(p95)
                } else {
                    randRead.append(try rate(pages.count * page, duration, title))
                    readP95.append(p95)
                }
            }
        }
        let seq = "1 MiB requests across a \(plan.fileMiB) MiB file."
        let random = "\(plan.randomOperations) random 4 KiB requests per pass."
        try session.metric("storage.sequentialRead", "Sequential read", "MiB/s", seqRead, method: seq)
        try session.metric("storage.sequentialWrite", "Sequential write", "MiB/s", seqWrite, method: seq + " Includes fsync.")
        try session.metric("storage.randomRead", "Random read", "MiB/s", randRead, method: random)
        try session.metric("storage.randomWrite", "Random write", "MiB/s", randWrite, method: random + " Includes fsync.")
        for (action, latencies, trend) in [("read", readLatency, readP95), ("write", writeLatency, writeP95)] {
            let sorted = latencies.sorted()
            let median = (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
            let p95 = sorted[Int(ceil(0.95 * Double(sorted.count))) - 1]
            let value = "p50 \(BenchFormat.number(median, 3)) ms · p95 \(BenchFormat.number(p95, 3)) ms"
            session.findings.append(Finding("storage.\(action).latency", .storage, "Random \(action) latency", value,
                                            detail: "\(sorted.count) individual 4 KiB operations excluding the final flush. Samples give each pass’s p95 in milliseconds.",
                                            source: session.source, samples: trend))
        }
        session.findings.append(Finding("storage.validation", .storage, "Readback verification",
                                        "\(BenchFormat.number(Double(written) / Double(block), 2)) MiB written and verified",
                                        status: .passed, detail: "Unlinked temporary file, queue depth one. Short filesystem test. Controller and OS caches may affect results.",
                                        source: session.source, confidence: .high))
    }
}
