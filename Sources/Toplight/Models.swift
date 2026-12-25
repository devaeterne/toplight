import AppKit
import NotchCore
import Observation

@MainActor @Observable final class AgentModel {
    private(set) var sessions: [AgentSession] = []
    private(set) var justFinished = false
    var busyCount: Int { sessions.count { $0.state == .busy } }
    var otherCount: Int { sessions.count { if case .other = $0.state { true } else { false } } }

    @ObservationIgnored private var finishReset: Task<Void, Never>?

    func start(while enabled: @escaping @MainActor () -> Bool) {
        Task.detached(priority: .utility) { [weak self] in
            let reader = AgentSessionReader()
            while true {
                let next = await enabled() ? reader.read() : []
                guard let self else { return }
                await self.apply(next)
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private func apply(_ next: [AgentSession]) {
        let wasBusy = Set(sessions.filter { $0.state == .busy }.map(\.id))
        if next.contains(where: { $0.state == .idle && wasBusy.contains($0.id) }) {
            justFinished = true
            finishReset?.cancel()
            finishReset = Task { [weak self] in
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled { self?.justFinished = false }
            }
        }
        if next != sessions { sessions = next }
    }

    /// Brings forward the app (Claude, Terminal, VS Code…) that owns the session's process.
    func reveal(_ session: AgentSession) {
        var pid = session.pid
        for _ in 0..<12 where pid > 1 {
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
                app.activate()
                return
            }
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return }
            pid = Int32(info.pbi_ppid)
        }
    }
}

@MainActor @Observable final class MusicModel {
    private(set) var now: NowPlaying?
    private(set) var running: Player?
    private(set) var problem: String?

    func start() {
        for player in Player.allCases {
            DistributedNotificationCenter.default().addObserver(
                forName: player.notification, object: nil, queue: .main
            ) { [weak self] note in
                let state = NowPlaying(player: player, userInfo: note.userInfo)
                MainActor.assumeIsolated { self?.received(state, from: player) }
            }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRunning() }
            }
        }
        refreshRunning()
        // Ask for the current track only if permission already exists; the prompt waits for a button press.
        if let running, Self.isAuthorized(running) { Task { await query(running) } }
    }

    private func received(_ state: NowPlaying?, from player: Player) {
        // A pause in one player must not hide the one that is playing.
        if let now, now.isPlaying, now.player != player, state?.isPlaying != true { return }
        now = state
        refreshRunning()
    }

    private func refreshRunning() {
        // runningApplications(withBundleIdentifier:) sometimes returns nothing for an open app while others start or quit.
        let open = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        func isRunning(_ p: Player) -> Bool { open.contains(p.rawValue) }
        if let current = now?.player, !isRunning(current) { now = nil }
        running = now?.player ?? Player.allCases.first(where: isRunning)
    }

    enum Command: String { case playpause, next = "next track", previous = "previous track" }

    func send(_ command: Command) {
        guard let player = running else { return }
        Task {
            guard await run("tell application id \"\(player.rawValue)\" to \(command.rawValue)", player) != nil else { return }
            try? await Task.sleep(for: .milliseconds(300))
            await query(player)
        }
    }

    private func query(_ player: Player) async {
        guard let output = await run(NowPlaying.stateScript(player), player) else { return }
        received(NowPlaying(player: player, scriptOutput: output), from: player)
    }

    private func run(_ script: String, _ player: Player) async -> String? {
        let output = await Task.detached { () -> String? in
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(filePath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines) : nil
        }.value
        problem = output == nil ? L("\(player.title) did not respond. Check its Automation permission.") : nil
        return output
    }

    private static func isAuthorized(_ player: Player) -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: player.rawValue)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false) == noErr
    }
}

@MainActor @Observable final class TrayModel {
    private static let key = "trayPaths"
    private(set) var list = TrayList(paths: UserDefaults.standard.stringArray(forKey: key) ?? [])

    func add(_ urls: [URL]) { list.add(urls); save() }
    func remove(_ url: URL) { list.remove(url); save() }
    func clear() { list.clear(); save() }
    func refresh() { list.dropMissing(); save() }
    func airDrop() {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: list.files) else { return }
        NSApp.activate()
        service.perform(withItems: list.files)
    }
    private func save() { UserDefaults.standard.set(list.paths, forKey: Self.key) }
}

@MainActor @Observable final class AppModel {
    let agents = AgentModel()
    let music = MusicModel()
    let tray = TrayModel()
    let brain = BrainModel()
    let controls = ControlsModel()
    let settings = SettingsModel()
    var showingSettings = false
    var expanded = false
    var dropTargeted = false
    var notch = CGSize(width: 120, height: 24)

    var hasWings: Bool {
        showsAgents || showsMusic || showsTray
    }
    var showsAgents: Bool { settings.has(.agents) && (agents.busyCount + agents.otherCount > 0 || agents.justFinished) }
    var showsMusic: Bool { settings.has(.music) && music.now?.isPlaying == true }
    var showsTray: Bool { settings.has(.tray) && !tray.list.files.isEmpty }
    var layout: PanelLayout {
        PanelLayout(modules: settings.modules, notchHeight: notch.height,
                    scale: settings.scale.factor, showingSettings: showingSettings)
    }
    var compactSize: CGSize { CGSize(width: notch.width + (hasWings ? 88 : 0), height: notch.height) }
}
