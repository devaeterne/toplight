import Foundation
import Testing
@testable import NotchCore

private func tempDir() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "notch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private let toolUse = #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"description":"Run tests"}}]}}"#
private let toolResult = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1"}]}}"#

@Test func pendingToolIsShownUntilItsResultArrives() {
    #expect(AgentSessionReader.activity(inTail: Data(toolUse.utf8)) == "Bash: Run tests")
    #expect(AgentSessionReader.activity(inTail: Data((toolUse + "\n" + toolResult).utf8)) == nil)
}

@Test func newPromptAndCutLineAreHandled() {
    let prompt = #"{"type":"user","message":{"content":"merhaba"}}"#
    #expect(AgentSessionReader.activity(inTail: Data((toolUse + "\n" + prompt).utf8)) == nil)
    #expect(AgentSessionReader.activity(inTail: Data(("lf\":1}\n" + toolUse + "\n{\"type\":").utf8)) == "Bash: Run tests")
}

@Test func toolNamesAreShortened() {
    #expect(AgentSessionReader.describe("mcp__srv__do_it", [:]) == "do_it")
    #expect(AgentSessionReader.describe("Edit", ["file_path": "/a/b.swift"]) == "Edit: b.swift")
}

@Test func sessionsSkipDeadAndBrokenRecordsAndPutBusyFirst() throws {
    let root = try tempDir()
    defer { try? FileManager.default.removeItem(at: root) }
    let sessions = root.appending(path: "sessions"), project = root.appending(path: "projects/-x-My-App")
    for d in [sessions, project] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
    func write(_ pid: Int, _ status: String) throws {
        try Data(#"{"pid":\#(pid),"sessionId":"s\#(pid)","cwd":"/x/My App","status":"\#(status)","statusUpdatedAt":\#(pid)000}"#.utf8)
            .write(to: sessions.appending(path: "\(pid).json"))
    }
    try write(1, "busy"); try write(2, "idle"); try write(3, "busy"); try write(4, "waiting")
    try Data("nope".utf8).write(to: sessions.appending(path: "5.json"))
    try Data(toolUse.utf8).write(to: project.appending(path: "s1.jsonl"))
    let result = AgentSessionReader(root: root, isAlive: { $0 != 3 }).read()
    #expect(result.map(\.id) == ["s4", "s1", "s2"])
    #expect(result[0].state == .other("waiting"))
    #expect(result[1].activity == "Bash: Run tests")
    #expect(result[1].name == "My App")
}

@Test func nowPlayingParsesBothSources() {
    let info: [AnyHashable: Any] = ["Player State": "Playing", "Name": "Şarkı", "Artist": "Biri"]
    let expected = NowPlaying(player: .spotify, title: "Şarkı", artist: "Biri", isPlaying: true)
    #expect(NowPlaying(player: .spotify, userInfo: info) == expected)
    #expect(NowPlaying(player: .spotify, scriptOutput: "playing\nŞarkı\nBiri") == expected)
    #expect(NowPlaying(player: .music, userInfo: ["Player State": "Stopped", "Name": "x"]) == nil)
    #expect(NowPlaying(player: .music, scriptOutput: "stopped") == nil)
}

@Test func trayKeepsUniqueExistingFilesAndNeverDeletes() throws {
    let dir = try tempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    let a = dir.appending(path: "a.txt"), b = dir.appending(path: "b.txt")
    for f in [a, b] { try Data().write(to: f) }
    var tray = TrayList()
    tray.add([a, a, b, dir.appending(path: "missing")])
    #expect(tray.files.count == 2)
    tray.remove(a)
    #expect(tray.paths == [b.standardizedFileURL.path])
    #expect(FileManager.default.fileExists(atPath: a.path))
    try FileManager.default.removeItem(at: b)
    tray.dropMissing()
    #expect(tray.files.isEmpty)
}

@Test func geometryUsesNotchOrFallsBack() {
    let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    let g = NotchGeometry(screen: screen, safeTop: 32, left: CGRect(x: 0, y: 1085, width: 764, height: 32),
                          right: CGRect(x: 964, y: 1085, width: 764, height: 32))
    #expect(g.hasNotch && g.notch == CGSize(width: 200, height: 32))
    #expect(g.frame(for: g.notch) == CGRect(x: 764, y: 1085, width: 200, height: 32))
    #expect(!NotchGeometry(screen: screen, safeTop: 0, left: nil, right: nil).hasNotch)
}

private func snapshot(schema: String = "dasoftbrain.control.v1") -> Data {
    Data("""
    {"schema":"\(schema)","generated_at":"2026-12-24T22:39:37+00:00","extra":1,
     "tasks":[{"id":"a","title":"A","bucket":"Waiting","approval":true},{"id":"b","title":null,"bucket":"Blocked","approval":false}],
     "alfred":{"status":"Running","pipeline":"Idle"}}
    """.utf8)
}

@Test func brainSummaryReadsApprovalsAndAlfred() throws {
    let s = try #require(BrainSummary(data: snapshot()))
    #expect(s.approvals == ["A"] && s.blocked == 1)
    #expect(s.alfred == "Running" && s.alfredPipeline == "Idle")
    #expect(!s.isStale(at: s.generated.addingTimeInterval(120)))
    #expect(s.isStale(at: s.generated.addingTimeInterval(130)))
}

@Test func brainSummaryRejectsUnknownSchemaAndBrokenFile() {
    #expect(BrainSummary(data: snapshot(schema: "v2")) == nil)
    #expect(BrainSummary(data: Data("{".utf8)) == nil)
}

private let codexRow = #"{"timestamp":"2026-12-22T07:57:33.372Z","payload":{"rate_limits":{"limit_id":"codex","primary":{"used_percent":7.0,"window_minutes":300,"resets_at":1797941133},"secondary":{"used_percent":63.0,"window_minutes":10080,"resets_at":1798324315}}}}"#
private func claudeRow(_ at: String, _ used: Double) -> String {
    #"{"type":"rate_limit_event","written_at":"\#(at)","rate_limit_info":{"unifiedWindows":{"five_hour":{"utilization":\#(used),"resetsAt":1797856200}}}}"#
}

@Test func quotaReaderPicksNewestMeasurementNotNewestFile() throws {
    let home = try tempDir()
    defer { try? FileManager.default.removeItem(at: home) }
    func write(_ path: String, _ text: String) throws {
        let url = home.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    let base = "Library/Application Support/DaSoftBrain/universal-orchestration/"
    try write(base + "jobs/dash/r2/result.log", claudeRow("2026-12-21T09:22:00.000Z", 0.25) + "\n{\"type\":\"result\"}\n")
    try write(base + "quota/claude-probe-1/result.log", claudeRow("2026-12-21T07:35:59.356Z", 0))
    try write(".codex/sessions/2026/12/22/a.jsonl", codexRow + "\n{\"timestamp\":\"x\",\"payload\":{\"rate_limits\":null}}\n")
    let result = QuotaReader(home: home).read()
    #expect(result.map(\.id) == ["Claude-300", "Codex-300", "Codex-10080"])
    #expect(result.map(\.used) == [25, 7, 63])
    let now = Date(timeIntervalSince1970: 1798000000)
    #expect(result.map { $0.hasReset(at: now) } == [true, true, false])
}

@Test func quotaReaderWithoutRecordsIsEmpty() throws {
    let home = try tempDir()
    defer { try? FileManager.default.removeItem(at: home) }
    #expect(QuotaReader(home: home).read().isEmpty)
}

private func layout(_ m: [NotchModule], scale: CGFloat = 1, settings: Bool = false) -> PanelLayout {
    PanelLayout(modules: m, notchHeight: 32, scale: scale, showingSettings: settings)
}

@Test func layoutFollowsEnabledModules() {
    #expect(layout(NotchModule.allCases).rows == [.main, .controls, .brain])
    #expect(layout([.agents]).rows == [.main])
    #expect(layout([.music, .controls]).rows == [.music, .controls])
    #expect(layout([]).rows == [.empty])
    #expect(layout([], settings: true).rows == [.settings])
    #expect(layout(NotchModule.allCases).size == CGSize(width: 660, height: 434))
}

@Test func layoutFollowsOrder() {
    let l = layout([.brain, .agents, .controls, .tray, .music])
    #expect(l.rows == [.brain, .main, .controls])
    #expect(l.agentsFirst && l.trayFirst)
    let d = layout(NotchModule.allCases)
    #expect(!d.agentsFirst && !d.trayFirst)
}

@Test func scalingKeepsHeaderAtNotchHeight() {
    for scale in PanelScale.allCases {
        let l = layout([.controls], scale: scale.factor)
        #expect(abs(l.header * scale.factor - 28) < 0.001)
        #expect(l.size.width == (660 * scale.factor).rounded())
    }
}

@Test func savedOrderIsRepaired() {
    #expect(NotchModule.order(from: ["brain", "nope", "brain", "tray"]) == [.brain, .tray, .music, .agents, .controls])
    #expect(NotchModule.order(from: []) == NotchModule.allCases)
}

@Test func everyTextHasATurkishTranslation() throws {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let table = try #require(NSDictionary(contentsOf: root.appending(path: "Resources/tr.lproj/Localizable.strings")) as? [String: String])
    // Interpolations and format specifiers both become "#", so keys can be compared without types.
    func specifiers(_ s: String) -> [String] { s.matches(of: #/%(lld|@)/#).map { String($0.output.0) } }
    let known = Set(table.keys.map { $0.replacing(#/%(lld|@)/#, with: "#") })
    for (key, value) in table { #expect(specifiers(key) == specifiers(value)) }

    var used = Set<String>()
    let sources = root.appending(path: "Sources/Toplight")
    for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
        for part in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "L(\"").dropFirst() {
            var key = "", depth = 0
            for c in part {
                if depth > 0 { depth += c == "(" ? 1 : c == ")" ? -1 : 0 }
                else if c == "\"" { break }
                else if c == "(", key.last == "\\" { key.removeLast(); key += "#"; depth = 1 }
                else { key.append(c) }
            }
            used.insert(key)
        }
    }
    #expect(used.count > 50)
    #expect(used.subtracting(known) == [])
    #expect(known.subtracting(used) == [])
}
