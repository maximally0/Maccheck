import Foundation

public struct ExportOptions: Equatable, Sendable {
    public var includeIdentifiers: Bool
    public var includeNotes: Bool
    public init(includeIdentifiers: Bool = false, includeNotes: Bool = false) {
        self.includeIdentifiers = includeIdentifiers
        self.includeNotes = includeNotes
    }
}

enum Privacy {
    private static let importedPatterns = [
        #"(?:/Users/|/home/|file://|https?://(?!support\.apple\.com/))[^\s]+"#,
        #"(?<![\p{L}\p{N}._+\-])[\p{L}\p{N}._+\-]+@[\p{L}\p{N}.\-]+"#,
        #"\b(?:ssid|bssid|username|user|email|phone|network name|hostname|serial number|serial)\s*[:=]\s*.+$"#,
        #"\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b"#,
        #"\b[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}\b"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    /// Reopened reports can be edited outside MacCheck. Never trust even a "redacted" label.
    /// Do not let bidirectional controls obscure a value or known contact data reach the view.
    static func importedText(_ text: String) -> String {
        var cleaned = text.replacingOccurrences(of: #"[\p{Cc}\p{Cf}]+"#, with: " ", options: .regularExpression)
        for pattern in importedPatterns {
            cleaned = pattern.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned),
                                                       withTemplate: "[redacted]")
        }
        return cleaned
    }

    /// Notes are omitted by default. This second layer is best effort for opted-in text.
    static func note(_ text: String, includeIdentifiers: Bool, knownSecrets: [String]) -> String {
        var safe = String(decoding: text.utf8.prefix(4096), as: UTF8.self)
            .replacingOccurrences(of: #"[\p{Cc}\p{Cf}]+"#, with: " ", options: .regularExpression)
        if !includeIdentifiers {
            for secret in knownSecrets where secret.count >= 4 && secret.count <= 128 {
                safe = safe.replacingOccurrences(of: secret, with: "[redacted]", options: [.caseInsensitive])
            }
        }
        var patterns = [
            #"(?:/Users/|/home/)[^\s]+"#,
            #"(?:https?|file|ftp)://[^\s]+"#,
            #"(?<![\w.+\-])[\w.+\-]+@[\w.\-]+"#,
            #"(?:\b(?:ssid|bssid|wifi|wi-fi|username|user|account|network|email|phone)\s*[:=]\s*).*$"#,
            #"\b(?:[a-f0-9]{2}[:-]){5}[a-f0-9]{2}\b"#,
            #"\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b"#,
            #"\b[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}\b"#,
            #"\+?\d(?:[() .\-]*\d){8,}"#
        ]
        if !includeIdentifiers {
            patterns.append(#"\b(?=[a-z0-9]{8,20}\b)(?=[a-z0-9]*\d)[a-z0-9]+\b"#)
        }
        for pattern in patterns {
            safe = safe.replacingOccurrences(of: pattern, with: "[redacted]", options: [.regularExpression, .caseInsensitive])
        }
        return safe.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func finding(_ f: Finding, shareIDs: Bool, secrets: [String]) -> Finding {
        guard !shareIDs else { return f }
        let redact = { (raw: String) -> String in
            secrets.reduce(raw) { $0.replacingOccurrences(of: $1, with: "[redacted]", options: .caseInsensitive) }
        }
        return Finding(f.id, f.area, redact(f.title), f.sensitive ? "[redacted]" : redact(f.value),
                       status: f.status, detail: redact(f.detail), source: redact(f.source),
                       confidence: f.confidence, sensitive: f.sensitive, critical: f.critical, samples: f.samples)
    }
}

extension String {
    /// Only use in HTML text or quoted attribute contexts. MacCheck reports have no scripts.
    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    var markdownEscaped: String {
        let text = replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
        return text.reduce(into: "") { result, character in
            if "\\\u{60}*_{}[]()#+-.!|~".contains(character) { result.append("\\") }
            result.append(character)
        }.htmlEscaped
    }
}
