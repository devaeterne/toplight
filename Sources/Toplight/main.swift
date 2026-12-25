import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var controller: PanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = model.settings
        model.agents.start { settings.has(.agents) }
        model.music.start()
        model.brain.start { settings.has(.brain) }
        // --pinned keeps the panel open, for checking the layout without a mouse.
        let args = CommandLine.arguments
        model.showingSettings = args.contains("--settings")
        let controller = PanelController(model: model, pinned: args.contains("--pinned"), hover: !args.contains("--snapshot"))
        self.controller = controller
        // --snapshot <file.png> writes the panel's own drawing after 3 s and quits; no Screen Recording needed.
        if let i = args.firstIndex(of: "--snapshot"), args.indices.contains(i + 1) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                MainActor.assumeIsolated { controller.snapshot(to: URL(filePath: args[i + 1])) }
                NSApp.terminate(nil)
            }
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    // The delegate reference is weak; keep it alive for the whole run.
    withExtendedLifetime(delegate) { app.run() }
}
