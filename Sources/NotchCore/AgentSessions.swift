import Foundation

public enum AgentState: Equatable, Sendable {
    case busy, idle, other(String)

    init(_ raw: String?) {
        switch raw {
        case "busy": self = .busy
        case "idle": self = .idle
        default: self = .other(raw ?? "?")
        }
    }
}

public struct AgentSession: Identifiable, Equatable, Sendable {
    public let id: String
    public let pid: Int32
    public let name: String
    public let project: String
    public let state: AgentState
    public let since: Date?
    public var activity: String?
}

/// Reads Claude Code's own local files. Read-only: no hooks, no settings changes.
/// The format is undocumented, so anything unexpected is skipped rather than guessed.
public final class AgentSessionReader {
    private let root: URL
    private let isAlive: (Int32) -> Bool
    private var transcripts: [String: URL] = [:]
    private let fm = FileManager.default

    public init(
        root: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude"),
        isAlive: @escaping (Int32) -> Bool = { kill($0, 0) == 0 || errno == EPERM }
    ) {
        self.root = root
        self.isAlive = isAlive
    }

    private struct Record: Decodable {
        let pid: Int32
        let sessionId: String
        let cwd: String
        let name: String?
        let status: String?
        let statusUpdatedAt: Double?
    }

    public func read() -> [AgentSession] {
        let dir = root.appending(path: "sessions")
        // Only .json: the sibling .key files are secrets and are never opened.
        let files = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
        let sessions = files.compactMap { url -> AgentSession? in
            guard let data = try? Data(contentsOf: url),
                  let r = try? JSONDecoder().decode(Record.self, from: data),
                  isAlive(r.pid) else { return nil }
            let project = URL(filePath: r.cwd).lastPathComponent
            let state = AgentState(r.status)
            return AgentSession(
                id: r.sessionId, pid: r.pid, name: r.name ?? project, project: project, state: state,
                since: r.statusUpdatedAt.map { Date(timeIntervalSince1970: $0 / 1000) },
                activity: state == .busy ? activity(sessionId: r.sessionId, cwd: r.cwd) : nil)
        }
        return sessions.sorted {
            if ($0.state == .idle) != ($1.state == .idle) { return $1.state == .idle }
            return ($0.since ?? .distantPast) > ($1.since ?? .distantPast)
        }
    }

    private func activity(sessionId: String, cwd: String) -> String? {
        guard let url = transcript(sessionId: sessionId, cwd: cwd),
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > 262_144 ? size - 262_144 : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        return Self.activity(inTail: data)
    }

    private func transcript(sessionId: String, cwd: String) -> URL? {
        if let hit = transcripts[sessionId], fm.fileExists(atPath: hit.path) { return hit }
        let projects = root.appending(path: "projects")
        let encoded = String(cwd.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        let file = "\(sessionId).jsonl"
        var candidates = [projects.appending(path: encoded)]
        candidates += (try? fm.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? []
        let found = candidates.map { $0.appending(path: file) }.first { fm.fileExists(atPath: $0.path) }
        transcripts[sessionId] = found
        return found
    }

    /// Latest tool call that has no result yet; nil while the model is thinking.
    public static func activity(inTail data: Data) -> String? {
        var finished = Set<String>()
        for line in data.split(separator: UInt8(ascii: "\n")).reversed() {
            guard let row = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let type = row["type"] as? String, type == "assistant" || type == "user",
                  row["isSidechain"] as? Bool != true,
                  let message = row["message"] as? [String: Any] else { continue }
            guard let blocks = message["content"] as? [[String: Any]] else {
                if type == "user" { return nil }
                continue
            }
            for block in blocks.reversed() {
                switch block["type"] as? String {
                case "tool_result":
                    if let id = block["tool_use_id"] as? String { finished.insert(id) }
                case "tool_use":
                    guard let id = block["id"] as? String, let name = block["name"] as? String else { continue }
                    return finished.contains(id) ? nil : describe(name, block["input"] as? [String: Any] ?? [:])
                default: break
                }
            }
        }
        return nil
    }

    static func describe(_ tool: String, _ input: [String: Any]) -> String {
        let short = tool.components(separatedBy: "__").last ?? tool
        if let text = input["description"] as? String, !text.isEmpty { return "\(short): \(text)" }
        if let path = input["file_path"] as? String { return "\(short): \(URL(filePath: path).lastPathComponent)" }
        return short
    }
}
