import Foundation

struct ReliabilityProbe {
    enum Event: String, CaseIterable {
        case panic, gpu, wake, shutdown
        var title: String {
            switch self {
            case .panic: return "Kernel panic reports"
            case .gpu: return "GPU restart reports"
            case .wake: return "Sleep or wake failure reports"
            case .shutdown: return "Shutdown stall reports"
            }
        }

        /// Match only system report conventions, never inspect crash report contents.
        init?(fileName: String) {
            let name = fileName.lowercased()
            guard name.utf8.count <= 512, !name.contains("/"), !name.hasPrefix(".") else { return nil }
            if name.hasSuffix(".panic") ||
                ((name.hasPrefix("panic-full-") || name.hasPrefix("panic-base-")) && name.hasSuffix(".ips")) {
                self = .panic
            } else if name.hasSuffix(".gpurestart") ||
                       (name.hasPrefix("gpurestart-") && name.hasSuffix(".ips")) {
                self = .gpu
            } else if (name.hasPrefix("sleep wake failure") || name.hasPrefix("sleepwakefailure")) &&
                       (name.hasSuffix(".diag") || name.hasSuffix(".ips")) {
                self = .wake
            } else if name.hasSuffix(".shutdownstall") ||
                       (name.hasPrefix("shutdownstall") && name.hasSuffix(".ips")) {
                self = .shutdown
            } else { return nil }
        }
    }

    var counts: [Event: Int] = [:]
    var complete = false
    var logOutput: String?
    var recent: [Event: Int] = [:]
    var windowDays = 30

    /// Keep coarse counts only. A future timestamp makes the history incomplete.
    mutating func record(_ type: Event, modified: Date, now: Date) -> Bool {
        let age = now.timeIntervalSince(modified)
        guard age.isFinite, age >= 0 else { return false }
        if age <= Double(windowDays) * 86_400 { counts[type, default: 0] += 1 }
        if age <= 7 * 86_400 { recent[type, default: 0] += 1 }
        return true
    }

    static func shutdownCodes(_ output: String?) -> [Int] {
        guard let output else { return [] }
        return output.split(whereSeparator: \.isNewline).compactMap { line in
            guard line.utf8.count <= 32_768 else { return nil }
            let event = ProbeValue.json(Data(line.utf8))
            guard let message = ProbeValue.text(event["eventMessage"]),
                  let raw = ProbeValue.capture(message, #"^Previous shutdown cause:\s*(-?[0-9]{1,5})$"#)
            else { return nil }
            return Int(raw)
        }
    }

    func findings() -> [Finding] {
        var result = Event.allCases.map { event -> Finding in
            let n = counts[event] ?? 0
            let description = n > 0 ? "\(n) visible within \(windowDays) days" : complete ? "None visible in \(windowDays) days" : "History incomplete"
            let recency = n > 0 ? "\(recent[event, default: 0]) visible in the past 7 days. " : ""
            return Finding("reliability.\(event.rawValue)", .reliability, event.title, description,
                           status: n > 0 ? .warning : complete ? .info : .inconclusive,
                           detail: recency + "Counts use file modification dates. One incident can produce multiple files. Reports can expire. Software and accessories can also cause failures.",
                           source: "System DiagnosticReports · metadata only", confidence: .low)
        }
        let codes = Self.shutdownCodes(logOutput)
        let values = Set(codes).sorted().prefix(10).map(String.init).joined(separator: ", ")
        result.append(Finding("reliability.causes", .reliability, "Previous shutdown indicators",
                              codes.isEmpty ? "No readable cause codes" : "\(codes.count) records · codes \(values)",
                              status: codes.isEmpty ? .inconclusive : .info,
                              detail: "Seven-day kernel history where available. Apple does not publish a universal cause-code map. Ask about unexplained restarts and review SSD unsafe shutdown counters.",
                              source: "Unified log · kernel shutdown metadata", confidence: .low))
        return result
    }
}

#if os(macOS)
extension LocalProbe {
    func reliability() -> [Finding] {
        context.progress(0.1, "Counting system fault reports without opening them")
        var probe = ReliabilityProbe(windowDays: context.mode == .forensic ? 90 : 30)
        let reports = URL(fileURLWithPath: "/Library/Logs/DiagnosticReports", isDirectory: true)
        let now = Date()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        let manager = FileManager.default
        var incomplete = false
        for directory in [reports, reports.appendingPathComponent("Retired", isDirectory: true)] {
            if directory != reports && !manager.fileExists(atPath: directory.path) { continue }
            guard (try? directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
                  let listing = manager.enumerator(at: directory, includingPropertiesForKeys: nil,
                                                   options: [.skipsSubdirectoryDescendants, .skipsHiddenFiles],
                                                   errorHandler: { _, _ in incomplete = true; return false }) else {
                incomplete = true
                break
            }
            var visited = 0
            for case let url as URL in listing {
                visited += 1
                if visited > 4_096 || context.isCancelled() { incomplete = true; break }
                guard let type = ReliabilityProbe.Event(fileName: url.lastPathComponent) else { continue }
                guard let attributes = try? url.resourceValues(forKeys: keys), attributes.isRegularFile == true,
                      attributes.isSymbolicLink == false, let modified = attributes.contentModificationDate else {
                    incomplete = true
                    continue
                }
                if !probe.record(type, modified: modified, now: now) { incomplete = true }
            }
        }
        probe.complete = !incomplete
        context.progress(0.55, "Checking kernel shutdown metadata")
        probe.logOutput = output("/usr/bin/log", ["show", "--last", "7d", "--style", "ndjson", "--predicate",
                                                  #"process == "kernel" AND eventMessage BEGINSWITH "Previous shutdown cause:""#],
                                 seconds: 10)
        return probe.findings()
    }
}
#endif
