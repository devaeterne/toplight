import CoreGraphics

public enum NotchModule: String, CaseIterable, Sendable {
    case music, tray, agents, controls, brain

    /// Saved order, without duplicates or unknown names, plus any module it does not mention.
    public static func order(from saved: [String]) -> [NotchModule] {
        var result: [NotchModule] = []
        for module in saved.compactMap(NotchModule.init) + allCases where !result.contains(module) { result.append(module) }
        return result
    }
}

public enum PanelScale: String, CaseIterable, Sendable {
    case small, normal, large
    public var factor: CGFloat { self == .small ? 0.85 : self == .large ? 1.15 : 1 }
}

public enum PanelRow: Hashable, Sendable {
    case main, music, controls, brain, settings, empty

    public var height: CGFloat {
        switch self {
        case .main, .settings: 214
        case .music, .empty: 64
        case .controls: 48
        case .brain: 98
        }
    }
}

/// Rows of the open panel, top to bottom. Music, tray and agents share one block, placed where the
/// first of them stands in the user's order. Lengths are before scaling.
public struct PanelLayout: Equatable {
    public static let spacing: CGFloat = 10
    public static let bottom: CGFloat = 16
    private static let width: CGFloat = 660

    public let header: CGFloat
    public let rows: [PanelRow]
    public let agentsFirst: Bool
    public let trayFirst: Bool
    public let scale: CGFloat

    public init(modules: [NotchModule], notchHeight: CGFloat, scale: CGFloat = 1, showingSettings: Bool = false) {
        self.scale = scale
        // The header sits beside the physical notch, so its height on screen must not scale.
        header = max(notchHeight - 4, 22) / scale
        let side = modules.firstIndex { $0 == .music || $0 == .tray }
        let agents = modules.firstIndex(of: .agents)
        agentsFirst = agents.map { a in side.map { a < $0 } ?? true } ?? false
        trayFirst = modules.first { $0 == .music || $0 == .tray } == .tray

        var rows: [PanelRow] = []
        let block: PanelRow = modules.contains(.tray) || modules.contains(.agents) ? .main : .music
        for module in modules {
            let row: PanelRow = module == .controls ? .controls : module == .brain ? .brain : block
            if !rows.contains(row) { rows.append(row) }
        }
        self.rows = showingSettings ? [.settings] : rows.isEmpty ? [.empty] : rows
    }

    public var size: CGSize {
        let height = header + Self.bottom + rows.reduce(0) { $0 + $1.height + Self.spacing }
        return CGSize(width: (Self.width * scale).rounded(), height: (height * scale).rounded())
    }
}
