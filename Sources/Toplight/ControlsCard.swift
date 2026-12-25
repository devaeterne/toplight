import Observation
import SwiftUI

@MainActor @Observable final class ControlsModel {
    private(set) var volume: Double?
    private(set) var muted = false
    private(set) var brightness: Double?
    private(set) var battery: Battery?
    private(set) var wifi: WiFi?
    private(set) var wifiFailed = false

    func refresh() async {
        volume = SystemVolume.level
        muted = SystemVolume.isMuted
        brightness = SystemBrightness.level
        battery = Battery.read()
        wifi = await Task.detached { WiFi.read() }.value
    }
    func setVolume(_ value: Double) {
        SystemVolume.level = value
        if muted && value > 0 { SystemVolume.isMuted = false; muted = false }
        volume = value
    }
    func toggleMute() { SystemVolume.isMuted.toggle(); muted = SystemVolume.isMuted }
    func setBrightness(_ value: Double) { SystemBrightness.level = value; brightness = value }
    func toggleWiFi() {
        let on = wifi == .off
        Task {
            wifiFailed = await !Task.detached { WiFi.setPower(on) }.value
            await refresh()
        }
    }
}

struct ControlsCard: View {
    let controls: ControlsModel

    var body: some View {
        Card {
            HStack(spacing: 16) {
                if let volume = controls.volume {
                    HStack(spacing: 6) {
                        IconButton(controls.muted || volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                   controls.muted ? L("Unmute") : L("Mute")) { controls.toggleMute() }
                        LevelBar(name: L("Volume"), value: controls.muted ? 0 : volume) { controls.setVolume($0) }
                    }
                } else {
                    Label(L("This output has no volume control"), systemImage: "speaker.fill")
                        .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                if let brightness = controls.brightness {
                    HStack(spacing: 6) {
                        Image(systemName: "sun.max.fill").font(.system(size: 12, weight: .semibold)).frame(width: 24)
                        LevelBar(name: L("Brightness"), value: brightness) { controls.setBrightness($0) }
                    }
                }
                Spacer(minLength: 0)
                if let wifi = controls.wifi {
                    IconButton(wifi == .off ? "wifi.slash" : wifi == .searching ? "wifi.exclamationmark" : "wifi",
                               controls.wifiFailed ? L("Wi-Fi could not be changed") : wifi == .off ? L("Turn Wi-Fi on") : L("Turn Wi-Fi off")) { controls.toggleWiFi() }
                        .foregroundStyle(controls.wifiFailed ? .yellow : wifi == .connected ? .primary : .secondary)
                }
                if let battery = controls.battery {
                    HStack(spacing: 4) {
                        Text(percent(Double(battery.percent) / 100)).font(.system(size: 11, weight: .medium)).monospacedDigit()
                        Image(systemName: symbol(battery)).font(.system(size: 14))
                            .foregroundStyle(battery.pluggedIn ? .green : battery.percent <= 20 ? .red : .primary)
                    }
                    .fixedSize()
                    .help(battery.charging ? L("Charging") : battery.pluggedIn ? L("Plugged in") : L("On battery"))
                }
            }
            .frame(maxHeight: .infinity)
        }
        // Runs only while the panel is open, so a closed notch costs nothing here.
        .task {
            while !Task.isCancelled {
                await controls.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func symbol(_ b: Battery) -> String {
        if b.pluggedIn { return "battery.100percent.bolt" }
        return "battery.\([0, 25, 50, 75, 100].min { abs($0 - b.percent) < abs($1 - b.percent) }!)percent"
    }
}

/// The system Slider turns grey in a window that never becomes key, so this draws its own.
private struct LevelBar: View {
    let name: String
    let value: Double
    let set: (Double) -> Void
    @Environment(\.accent) private var accent

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(accent).frame(width: max(0, min(1, value)) * geo.size.width)
            }
            .frame(height: 6)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { set(min(max($0.location.x / geo.size.width, 0), 1)) })
        }
        .frame(minWidth: 80, maxWidth: 190)
        .help("\(name): \(percent(value))")
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(percent(value))
        .accessibilityAdjustableAction { set(min(max(value + ($0 == .increment ? 0.06 : -0.06), 0), 1)) }
    }
}
