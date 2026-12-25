import NotchCore
import Observation
import ServiceManagement
import SwiftUI

enum Accent: String, CaseIterable {
    case white, blue, purple, pink, orange, green

    var color: Color {
        switch self {
        case .white: .white
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .orange: .orange
        case .green: .green
        }
    }
    var title: String {
        switch self {
        case .white: "Beyaz"
        case .blue: "Mavi"
        case .purple: "Mor"
        case .pink: "Pembe"
        case .orange: "Turuncu"
        case .green: "Yeşil"
        }
    }
}

@MainActor @Observable final class SettingsModel {
    private static let defaults = UserDefaults.standard
    private(set) var enabled: Set<NotchModule>
    private(set) var order = NotchModule.order(from: defaults.stringArray(forKey: "moduleOrder") ?? [])
    var scale = PanelScale(rawValue: defaults.string(forKey: "panelScale") ?? "") ?? .normal {
        didSet { Self.defaults.set(scale.rawValue, forKey: "panelScale") }
    }
    var accent = Accent(rawValue: defaults.string(forKey: "accent") ?? "") ?? .white {
        didSet { Self.defaults.set(accent.rawValue, forKey: "accent") }
    }
    private(set) var login = SMAppService.mainApp.status
    private(set) var loginFailed = false

    init() {
        if let saved = Self.defaults.stringArray(forKey: "enabledModules") {
            enabled = Set(saved.compactMap(NotchModule.init))
        } else {
            enabled = Set(NotchModule.allCases)
            // Only useful on a Mac that runs the Brain Control Center.
            if !FileManager.default.fileExists(atPath: BrainSummary.defaultURL.path) { enabled.remove(.brain) }
        }
    }

    var modules: [NotchModule] { order.filter(enabled.contains) }
    func has(_ module: NotchModule) -> Bool { enabled.contains(module) }
    func toggle(_ module: NotchModule) {
        enabled.formSymmetricDifference([module])
        Self.defaults.set(enabled.map(\.rawValue).sorted(), forKey: "enabledModules")
    }
    func move(_ module: NotchModule, by step: Int) {
        guard let i = order.firstIndex(of: module), order.indices.contains(i + step) else { return }
        order.swapAt(i, i + step)
        Self.defaults.set(order.map(\.rawValue), forKey: "moduleOrder")
    }

    /// Changes the login item only when the user presses the button.
    func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
            loginFailed = false
        } catch {
            loginFailed = service.status != .requiresApproval
        }
        login = service.status
        if login == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
    func refreshLogin() { login = SMAppService.mainApp.status }
}

struct SettingsCard: View {
    let settings: SettingsModel

    var body: some View {
        HStack(spacing: PanelLayout.spacing) {
            Card { modules }
            Card { appearance }
        }
        .onAppear { settings.refreshLogin() }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).frame(height: 20)
    }

    private var modules: some View {
        VStack(alignment: .leading, spacing: 2) {
            heading("Modüller ve sıra")
            ForEach(settings.order, id: \.self) { module in
                let on = settings.has(module), info = Self.info[module]!
                HStack(spacing: 0) {
                    Button { settings.toggle(module) } label: {
                        HStack(spacing: 8) {
                            Check(on: on, color: settings.accent.color)
                            Image(systemName: info.symbol).font(.system(size: 12)).frame(width: 20)
                            Text(info.title).font(.system(size: 12, weight: .medium))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(on ? .primary : .secondary)
                        .frame(height: 30)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(on ? "Açık" : "Kapalı")
                    .help(info.detail)
                    IconButton("chevron.up", "\(info.title): yukarı taşı", size: 10) { settings.move(module, by: -1) }
                        .disabled(module == settings.order.first).opacity(module == settings.order.first ? 0.25 : 1)
                    IconButton("chevron.down", "\(info.title): aşağı taşı", size: 10) { settings.move(module, by: 1) }
                        .disabled(module == settings.order.last).opacity(module == settings.order.last ? 0.25 : 1)
                }
            }
        }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading("Boyut")
            HStack(spacing: 6) {
                ForEach(PanelScale.allCases, id: \.self) { scale in
                    let on = settings.scale == scale
                    Button { settings.scale = scale } label: {
                        Text(scale == .small ? "Küçük" : scale == .large ? "Büyük" : "Normal")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: 24)
                            .background(.white.opacity(on ? 0.22 : 0.07), in: .rect(cornerRadius: 7))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            heading("Renk")
            HStack(spacing: 10) {
                ForEach(Accent.allCases, id: \.self) { accent in
                    let on = settings.accent == accent
                    Button { settings.accent = accent } label: {
                        Circle().fill(accent.color).frame(width: 18, height: 18)
                            .padding(3)
                            .overlay { Circle().strokeBorder(.white.opacity(on ? 0.9 : 0), lineWidth: 1.5) }
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .help(accent.title)
                    .accessibilityLabel(accent.title)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Spacer(minLength: 0)
            Button { settings.toggleLogin() } label: {
                HStack(spacing: 8) {
                    Check(on: settings.login == .enabled, color: settings.accent.color)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Girişte başlat").font(.system(size: 12, weight: .medium))
                        if let note = loginNote { Text(note).font(.system(size: 10)).foregroundStyle(.yellow) }
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 30)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(settings.login == .enabled ? "Açık" : "Kapalı")
        }
    }

    private var loginNote: String? {
        if settings.loginFailed { return "Ayarlanamadı" }
        return settings.login == .requiresApproval ? "Sistem Ayarları'nda onay bekliyor" : nil
    }

    private static let info: [NotchModule: (title: String, symbol: String, detail: String)] = [
        .music: ("Müzik", "music.note", "Spotify ve Apple Music"),
        .tray: ("Tepsi", "tray.fill", "Dosya bekletme ve AirDrop"),
        .agents: ("Claude Code", "sparkles", "Açık oturumlar ve ne yaptıkları"),
        .controls: ("Kontroller", "slider.horizontal.3", "Ses, parlaklık, Wi-Fi ve pil"),
        .brain: ("Brain özeti", "brain", "Onaylar, kotalar ve ALFRED"),
    ]
}

private struct Check: View {
    let on: Bool
    let color: Color
    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 15))
            .symbolRenderingMode(.palette)
            .foregroundStyle(on ? (color == .white ? .black : .white) : Color.secondary, color)
    }
}
