import AppKit
import NotchCore
import SwiftUI

struct NotchView: View {
    let model: AppModel

    var body: some View {
        let size = model.expanded ? model.layout.size : model.compactSize
        let radius: CGFloat = model.expanded ? 24 : 10
        ZStack(alignment: .top) {
            if model.expanded {
                ExpandedView(model: model)
                    .frame(width: size.width / model.layout.scale, height: size.height / model.layout.scale)
                    .scaleEffect(model.layout.scale, anchor: .top)
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .transition(.opacity)
            } else if model.hasWings {
                CompactView(model: model).transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(.black)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .environment(\.accent, model.settings.accent.color)
    }
}

private struct CompactView: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if model.showsMusic {
                    Image(systemName: "waveform").foregroundStyle(model.settings.accent.color)
                        .symbolEffect(.variableColor.iterative)
                } else if model.showsTray {
                    Label("\(model.tray.list.files.count)", systemImage: "tray.fill").foregroundStyle(.secondary)
                }
            }.frame(width: 44)
            Spacer(minLength: 0)
            Group {
                if !model.showsAgents {
                    EmptyView()
                } else if model.agents.justFinished {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else if model.agents.otherCount > 0 {
                    Label("\(model.agents.otherCount)", systemImage: "exclamationmark.circle.fill").foregroundStyle(.yellow)
                } else if model.agents.busyCount > 0 {
                    Label("\(model.agents.busyCount)", systemImage: "sparkles").foregroundStyle(.orange)
                }
            }.frame(width: 44)
        }
        .font(.system(size: 11, weight: .semibold))
        .labelStyle(TightLabel())
        .frame(maxHeight: .infinity)
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title.monospacedDigit() }
    }
}

private struct ExpandedView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: PanelLayout.spacing) {
            HStack(spacing: 2) {
                Text("Toplight").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                IconButton(model.showingSettings ? "checkmark" : "gearshape.fill", model.showingSettings ? L("Done") : L("Settings")) {
                    model.showingSettings.toggle()
                }
                IconButton("power", L("Quit Toplight")) { NSApp.terminate(nil) }
            }
            .frame(height: model.layout.header)
            ForEach(model.layout.rows, id: \.self) { row in
                content(of: row).frame(height: row.height)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, PanelLayout.bottom)
    }

    @ViewBuilder private func content(of row: PanelRow) -> some View {
        switch row {
        case .settings: SettingsCard(settings: model.settings)
        case .controls: ControlsCard(controls: model.controls)
        case .brain: BrainCard(brain: model.brain)
        case .music: MusicCard(music: model.music)
        case .main: main
        case .empty:
            Text(L("No modules are on. Choose some with the gear icon.")).font(.system(size: 12)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var main: some View {
        let settings = model.settings, layout = model.layout
        return HStack(spacing: PanelLayout.spacing) {
            if settings.has(.agents) && layout.agentsFirst { AgentCard(agents: model.agents) }
            if settings.has(.music) || settings.has(.tray) {
                VStack(spacing: PanelLayout.spacing) {
                    if settings.has(.tray) && layout.trayFirst { TrayCard(tray: model.tray, targeted: model.dropTargeted) }
                    if settings.has(.music) { MusicCard(music: model.music).frame(height: PanelRow.music.height) }
                    if settings.has(.tray) && !layout.trayFirst { TrayCard(tray: model.tray, targeted: model.dropTargeted) }
                }
            }
            if settings.has(.agents) && !layout.agentsFirst { AgentCard(agents: model.agents) }
        }
    }
}

// Written out because the @Entry macro may be missing when building with Command Line Tools only.
private struct AccentKey: EnvironmentKey { static let defaultValue = Color.white }
extension EnvironmentValues {
    var accent: Color {
        get { self[AccentKey.self] }
        set { self[AccentKey.self] = newValue }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

struct IconButton: View {
    let symbol: String, help: String, size: CGFloat, action: () -> Void
    @State private var hovering = false

    init(_ symbol: String, _ help: String, size: CGFloat = 12, action: @escaping () -> Void) {
        self.symbol = symbol; self.help = help; self.size = size; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .frame(width: size + 12, height: size + 10)
                .background(.white.opacity(hovering ? 0.15 : 0), in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct MusicCard: View {
    let music: MusicModel

    var body: some View {
        Card {
            HStack(spacing: 10) {
                if let player = music.running, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 36, height: 36)
                } else {
                    Image(systemName: "music.note").font(.system(size: 18)).foregroundStyle(.secondary).frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(music.now?.title ?? music.running?.title ?? L("No music app open")).font(.system(size: 12, weight: .semibold))
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .help(music.problem ?? music.now?.title ?? "")
                Spacer(minLength: 0)
                if music.running != nil {
                    HStack(spacing: 0) {
                        IconButton("backward.fill", L("Previous")) { music.send(.previous) }
                        IconButton(music.now?.isPlaying == true ? "pause.fill" : "play.fill", L("Play / pause"), size: 15) { music.send(.playpause) }
                        IconButton("forward.fill", L("Next")) { music.send(.next) }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var subtitle: String {
        if music.problem != nil { return L("Automation permission needed") }
        if let now = music.now { return now.artist }
        return music.running == nil ? L("Open Spotify or Apple Music") : L("Current track unknown")
    }
}

private struct TrayCard: View {
    let tray: TrayModel
    let targeted: Bool
    @Environment(\.accent) private var accent

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 2) {
                    Text(L("Tray")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if !tray.list.files.isEmpty {
                        IconButton("dot.radiowaves.left.and.right", L("Send all with AirDrop"), size: 11) { tray.airDrop() }
                        IconButton("xmark", L("Empty the tray (files are kept)"), size: 10) { tray.clear() }
                    }
                }
                .frame(height: 20)
                if tray.list.files.isEmpty {
                    Text(targeted ? L("Drop") : L("Drag files here"))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach(tray.list.files, id: \.path) { TrayItem(url: $0, tray: tray) } }
                    }
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(targeted ? accent : .clear, lineWidth: 2)
        }
    }
}

private struct TrayItem: View {
    let url: URL
    let tray: TrayModel
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 38, height: 38)
            Text(url.lastPathComponent).font(.system(size: 10)).lineLimit(1).truncationMode(.middle)
        }
        .frame(width: 66)
        .contentShape(.rect)
        .overlay(alignment: .topTrailing) {
            if hovering { IconButton("xmark.circle.fill", L("Remove from tray"), size: 11) { tray.remove(url) } }
        }
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button(L("Open")) { NSWorkspace.shared.open(url) }
            Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button(L("Remove from tray")) { tray.remove(url) }
        }
        .help(url.path)
    }
}

private struct AgentCard: View {
    let agents: AgentModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Claude Code").foregroundStyle(.secondary)
                    Spacer()
                    if agents.busyCount > 0 { Text(L("\(agents.busyCount) working")).foregroundStyle(.orange) }
                }
                .font(.system(size: 11, weight: .semibold))
                .frame(height: 20)
                if agents.sessions.isEmpty {
                    Text(L("No open sessions")).font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 2) { ForEach(agents.sessions) { AgentRow(session: $0, agents: agents) } }
                    }
                }
            }
        }
    }
}

private struct AgentRow: View {
    let session: AgentSession
    let agents: AgentModel
    @State private var hovering = false

    var body: some View {
        Button { agents.reveal(session) } label: {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(session.name).font(.system(size: 12, weight: .medium))
                    Text(detail).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 4)
                if session.state != .idle, let since = session.since {
                    Text(since, style: .timer).font(.system(size: 10)).monospacedDigit().foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing).frame(width: 48, alignment: .trailing)
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(.white.opacity(hovering ? 0.1 : 0), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(L("\(session.project): bring its app forward"))
    }

    private var color: Color {
        switch session.state { case .busy: .orange; case .idle: .gray; case .other: .yellow }
    }
    private var detail: String {
        switch session.state {
        case .busy: session.activity ?? L("Thinking")
        case .idle: L("Idle · \(session.project)")
        case .other(let raw): raw == "waiting" ? L("Waiting for you") : L("Status: \(raw)")
        }
    }
}
