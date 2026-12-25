import Foundation

public enum Player: String, CaseIterable, Sendable {
    case spotify = "com.spotify.client"
    case music = "com.apple.Music"

    public var title: String { self == .spotify ? "Spotify" : "Apple Music" }
    public var notification: Notification.Name {
        .init(self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo")
    }
}

public struct NowPlaying: Equatable, Sendable {
    public let player: Player
    public let title: String
    public let artist: String
    public let isPlaying: Bool

    public init(player: Player, title: String, artist: String, isPlaying: Bool) {
        self.player = player; self.title = title; self.artist = artist; self.isPlaying = isPlaying
    }

    /// Broadcast that both players send on every change; needs no permission.
    public init?(player: Player, userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo, let state = info["Player State"] as? String, state != "Stopped",
              let title = info["Name"] as? String, !title.isEmpty else { return nil }
        self.init(player: player, title: title, artist: info["Artist"] as? String ?? "", isPlaying: state == "Playing")
    }

    /// Output of `stateScript`: state, title and artist on separate lines.
    public init?(player: Player, scriptOutput: String) {
        let lines = scriptOutput.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.count >= 3, lines[0] == "playing" || lines[0] == "paused", !lines[1].isEmpty else { return nil }
        self.init(player: player, title: lines[1], artist: lines[2], isPlaying: lines[0] == "playing")
    }

    public static func stateScript(_ player: Player) -> String {
        """
        tell application id "\(player.rawValue)"
        set s to player state as text
        if s is "stopped" then return s
        return s & linefeed & (name of current track) & linefeed & (artist of current track)
        end tell
        """
    }
}
