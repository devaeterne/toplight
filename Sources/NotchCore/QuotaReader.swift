import Foundation

public struct QuotaReading: Equatable, Sendable, Identifiable {
    public let provider: String
    public let minutes: Int
    public let used: Double
    public let measured: Date
    public let resets: Date?
    public var id: String { "\(provider)-\(minutes)" }

    /// After the reset time the old percentage says nothing about current usage.
    public func hasReset(at now: Date = .now) -> Bool { resets.map { $0 <= now } ?? false }
}

/// Finds the newest usage reading that Codex and the Brain dispatcher already left on disk.
/// Read-only: starts no model call and writes nothing.
public struct QuotaReader: Sendable {
    private let codexSessions: URL
    private let orchestration: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        codexSessions = home.appending(path: ".codex/sessions")
        orchestration = home.appending(path: "Library/Application Support/DaSoftBrain/universal-orchestration")
    }

    public func read() -> [QuotaReading] {
        let claude = newest(in: ["jobs", "quota"].flatMap {
            Self.files(under: orchestration.appending(path: $0)) { $0.lastPathComponent == "result.log" }
        }, marker: "\"rate_limit_event\"", parse: Self.claude)
        let codex = newest(in: Self.files(under: codexSessions) { $0.pathExtension == "jsonl" },
                           marker: "\"rate_limits\"", parse: Self.codex)
        return claude + codex
    }

    private static func files(under root: URL, where keep: (URL) -> Bool) -> [(url: URL, modified: Date)] {
        guard let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return [] }
        return walker.compactMap { item in
            guard let url = item as? URL, keep(url),
                  let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            else { return nil }
            return (url, date)
        }
    }

    private func newest(in files: [(url: URL, modified: Date)], marker: String, parse: (Data) -> [QuotaReading]) -> [QuotaReading] {
        var best: [QuotaReading] = []
        var checked = 0
        for file in files.sorted(by: { $0.modified > $1.modified }) {
            // A file cannot hold a reading newer than its own last write.
            if let found = best.first?.measured, file.modified <= found { break }
            if checked == 20 { break }
            checked += 1
            let found = Self.lastReading(in: file.url, marker: Data(marker.utf8), parse: parse)
            if let date = found.first?.measured, date > best.first?.measured ?? .distantPast { best = found }
        }
        return best
    }

    private static func lastReading(in url: URL, marker: Data, parse: (Data) -> [QuotaReading]) -> [QuotaReading] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return [] }
        var end = data.endIndex
        while let hit = data.range(of: marker, options: .backwards, in: data.startIndex..<end) {
            let newline = UInt8(ascii: "\n")
            let start = data[..<hit.lowerBound].lastIndex(of: newline).map { $0 + 1 } ?? data.startIndex
            let stop = data[hit.upperBound...].firstIndex(of: newline) ?? data.endIndex
            let readings = parse(Data(data[start..<stop]))
            if !readings.isEmpty { return readings }
            end = start
        }
        return []
    }

    static func codex(_ line: Data) -> [QuotaReading] {
        struct Row: Decodable {
            struct Payload: Decodable { let rate_limits: Limits? }
            struct Limits: Decodable { let limit_id: String?, primary: Window?, secondary: Window? }
            struct Window: Decodable { let used_percent: Double, window_minutes: Int, resets_at: Double? }
            let timestamp: String
            let payload: Payload
        }
        guard let row = try? JSONDecoder().decode(Row.self, from: line), let at = date(row.timestamp),
              let limits = row.payload.rate_limits, limits.limit_id ?? "codex" == "codex" else { return [] }
        return [limits.primary, limits.secondary].compactMap { $0 }.map {
            QuotaReading(provider: "Codex", minutes: $0.window_minutes, used: $0.used_percent, measured: at,
                         resets: $0.resets_at.map(Date.init(timeIntervalSince1970:)))
        }
    }

    static func claude(_ line: Data) -> [QuotaReading] {
        struct Row: Decodable {
            struct Info: Decodable { let unifiedWindows: [String: Window]? }
            struct Window: Decodable { let utilization: Double?, resetsAt: Double? }
            let type: String, written_at: String
            let rate_limit_info: Info
        }
        guard let row = try? JSONDecoder().decode(Row.self, from: line), row.type == "rate_limit_event",
              let at = date(row.written_at) else { return [] }
        return [("five_hour", 300), ("seven_day", 10080)].compactMap { key, minutes in
            guard let window = row.rate_limit_info.unifiedWindows?[key], let used = window.utilization else { return nil }
            return QuotaReading(provider: "Claude", minutes: minutes, used: used * 100, measured: at,
                                resets: window.resetsAt.map(Date.init(timeIntervalSince1970:)))
        }
    }

    private static func date(_ raw: String) -> Date? {
        (try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(raw, strategy: .iso8601))
    }
}
