import Foundation

/// The parts of Control Center's local snapshot that the notch shows. Read-only.
public struct BrainSummary: Equatable, Sendable {
    public let generated: Date
    public let approvals: [String]
    public let blocked: Int
    public let alfred: String
    public let alfredPipeline: String?

    /// Same limit as Control Center, which rewrites the file every 60 seconds.
    public func isStale(at now: Date = .now) -> Bool { now.timeIntervalSince(generated) > 125 }

    public static let defaultURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/DaSoftBrain/control-center-snapshot.json")

    private struct File: Decodable {
        struct Item: Decodable { let title: String?, id: String, bucket: String, approval: Bool }
        struct Alfred: Decodable { let status: String, pipeline: String? }
        let schema, generated_at: String
        let tasks: [Item]
        let alfred: Alfred?
    }

    public init?(data: Data) {
        guard let file = try? JSONDecoder().decode(File.self, from: data),
              file.schema == "dasoftbrain.control.v1",
              let generated = Self.date(file.generated_at) else { return nil }
        self.generated = generated
        approvals = file.tasks.filter(\.approval).map { $0.title ?? $0.id }
        blocked = file.tasks.count { $0.bucket == "Blocked" }
        alfred = file.alfred?.status ?? "Unknown"
        alfredPipeline = file.alfred?.pipeline
    }

    public static func read(_ url: URL = defaultURL) -> BrainSummary? {
        (try? Data(contentsOf: url)).flatMap(BrainSummary.init(data:))
    }

    private static func date(_ raw: String) -> Date? { try? Date(raw, strategy: .iso8601) }
}
