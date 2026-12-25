import AppKit
import NotchCore
import SwiftUI

final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar + 1
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class ClickThroughHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns hover and file drops, so both keep working while the window resizes.
final class NotchContainer: NSView {
    var acceptsDrop: () -> Bool = { true }
    var onHover: ((Bool) -> Void)?
    var onDrag: ((Bool) -> Void)?
    var onDrop: (([URL]) -> Void)?

    init(_ content: some View) {
        super.init(frame: .zero)
        let host = ClickThroughHost(rootView: content)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        registerForDraggedTypes([.fileURL])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    // Files dragged out of the tray come back as our own source; ignore those.
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSource == nil, acceptsDrop() else { return [] }
        onDrag?(true)
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { sender.draggingSource == nil && acceptsDrop() ? .copy : [] }
    override func draggingExited(_ sender: NSDraggingInfo?) { onDrag?(false) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        onDrop?(urls)
        onDrag?(false)
        return !urls.isEmpty
    }
}

@MainActor final class PanelController {
    private let model: AppModel
    private let panel = NotchPanel()
    private var geometry: NotchGeometry?
    private var closing: Task<Void, Never>?
    private let pinned: Bool

    init(model: AppModel, pinned: Bool, hover: Bool = true) {
        self.model = model
        self.pinned = pinned
        let container = NotchContainer(NotchView(model: model))
        if hover { container.onHover = { [weak self] in $0 ? self?.open() : self?.scheduleClose() } }
        container.onDrag = { [weak self] inside in
            self?.model.dropTargeted = inside
            inside ? self?.open() : self?.scheduleClose()
        }
        container.acceptsDrop = { [weak self] in self?.model.settings.has(.tray) ?? false }
        container.onDrop = { [weak self] in self?.model.tray.add($0) }
        panel.contentView = container
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.place() } }
        place()
        panel.orderFrontRegardless()
        observeCompactSize()
        if pinned { open() }
    }

    func snapshot(to url: URL) {
        guard let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    private func place() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first else { return }
        let g = NotchGeometry(screen: screen.frame, safeTop: screen.safeAreaInsets.top,
                              left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea)
        geometry = g
        model.notch = g.notch
        resize()
    }

    private func resize() {
        guard let geometry else { return }
        panel.setFrame(geometry.frame(for: model.expanded ? model.layout.size : model.compactSize), display: true)
    }

    private func observeCompactSize() {
        withObservationTracking { _ = (model.compactSize, model.layout) } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.closing == nil { self.resize() }
                self.observeCompactSize()
            }
        }
    }

    private func open() {
        closing?.cancel()
        closing = nil
        guard !model.expanded, let geometry else { return }
        model.tray.refresh()
        panel.setFrame(geometry.frame(for: model.layout.size), display: true)
        withAnimation(.spring(duration: 0.32, bounce: 0.18)) { model.expanded = true }
    }

    private func scheduleClose() {
        guard !pinned else { return }
        closing?.cancel()
        closing = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            // Stay open while a button is held: a file is being dragged out or towards the tray.
            while !Task.isCancelled, NSEvent.pressedMouseButtons != 0 { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled, let self else { return }
            if self.panel.frame.contains(NSEvent.mouseLocation) { self.closing = nil; return }
            withAnimation(.smooth(duration: 0.24)) { self.model.expanded = false }
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            self.closing = nil
            self.model.showingSettings = false
            self.resize()
        }
    }
}
