import Foundation

/// References to files, never copies: removing an entry leaves the file untouched.
public struct TrayList: Equatable {
    public private(set) var files: [URL] = []

    public init(paths: [String] = []) { add(paths.map { URL(filePath: $0) }) }
    public var paths: [String] { files.map(\.path) }

    public mutating func add(_ urls: [URL]) {
        for url in urls.map(\.standardizedFileURL)
        where url.isFileURL && !files.contains(where: { $0.path == url.path }) && FileManager.default.fileExists(atPath: url.path) {
            files.append(url)
        }
    }
    public mutating func remove(_ url: URL) { files.removeAll { $0.path == url.path } }
    public mutating func clear() { files = [] }
    public mutating func dropMissing() { files.removeAll { !FileManager.default.fileExists(atPath: $0.path) } }
}
