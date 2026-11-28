import AppKit

@MainActor
public final class PopupController: NSObject, NSWindowDelegate {
    private let title: String
    private let onSettings: () -> Void
    private let onQuit: () -> Void
    private let onVisibilityChanged: (Bool) -> Void
    private var model = PopupModel(sections: [])
    private var panel: NSPanel?
    private var header: PopupHeader?
    private var body: PopupBody?
    private var scroll: NSScrollView?
    public private(set) var isPinned = false
    public var isVisible: Bool { panel != nil }

    public init(title: String, onSettings: @escaping () -> Void, onQuit: @escaping () -> Void,
                onVisibilityChanged: @escaping (Bool) -> Void = { _ in }) {
        self.title = title
        self.onSettings = onSettings
        self.onQuit = onQuit
        self.onVisibilityChanged = onVisibilityChanged
    }

    public func update(_ model: PopupModel) {
        self.model = model
        guard let panel, let body else { return }
        let height = body.frame.height
        body.update(model)
        if height != body.frame.height, let screen = panel.screen {
            layout(at: NSPoint(x: panel.frame.midX, y: panel.frame.maxY), in: screen.visibleFrame)
        }
    }

    public func toggle(below anchor: NSView) {
        if isVisible { close() } else { show(below: anchor) }
    }

    public func show(below anchor: NSView) {
        guard panel == nil, let window = anchor.window, let screen = window.screen else { return }
        let rect = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let width = PopupBody.width + 16
        let panel = DetailPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: 100),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.title = title
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = .moveToActiveSpace
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.delegate = self
        panel.dismiss = { [weak self] in self?.close() }
        self.panel = panel

        let surface = NSVisualEffectView(frame: NSRect(origin: .zero, size: panel.frame.size))
        surface.material = .titlebar
        surface.blendingMode = .behindWindow
        surface.state = .active
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 6
        surface.layer?.masksToBounds = true
        panel.contentView = surface
        let header = PopupHeader(title: title, target: self, width: width)
        header.pinBeforeDragging = { [weak self] in self?.setPinned(true) }
        self.header = header
        surface.addSubview(header)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        surface.addSubview(scroll)
        let body = PopupBody()
        body.update(model)
        scroll.documentView = body
        self.scroll = scroll
        self.body = body
        layout(at: NSPoint(x: rect.midX, y: rect.minY - 3), in: screen.visibleFrame)
        body.scroll(.zero)
        panel.orderFrontRegardless()
        panel.makeKey()
        onVisibilityChanged(true)
    }

    public func close() {
        guard let panel else { return }
        panel.delegate = nil
        self.panel = nil
        panel.close()
        header = nil
        body = nil
        scroll = nil
        isPinned = false
        onVisibilityChanged(false)
    }

    public func windowDidResignKey(_ notification: Notification) {
        if !isPinned { close() }
    }

    private func layout(at anchor: NSPoint, in screen: NSRect) {
        guard let panel, let header, let body, let scroll else { return }
        let frame = Self.frame(at: anchor, bodyHeight: body.frame.height, screen: screen)
        panel.setFrame(frame, display: false)
        header.setFrameOrigin(NSPoint(x: 0, y: frame.height - 42))
        scroll.frame = NSRect(x: 8, y: 8, width: frame.width - 16, height: max(0, frame.height - 58))
    }

    static func frame(at anchor: NSPoint, bodyHeight: CGFloat, screen: NSRect) -> NSRect {
        let width = min(PopupBody.width + 16, screen.width)
        let height = min(bodyHeight + 58, screen.height)
        let inset = min(3, (screen.width - width) / 2)
        let x = max(screen.minX + inset, min(anchor.x - width / 2, screen.maxX - inset - width))
        let y = max(screen.minY, min(anchor.y, screen.maxY) - height)
        return NSRect(x: x, y: y, width: width, height: height)
    }

    private func setPinned(_ pinned: Bool) {
        isPinned = pinned
        header?.setPinned(pinned)
    }

    @objc func togglePin() { setPinned(!isPinned) }
    @objc func openSettings() {
        if !isPinned { close() }
        onSettings()
    }
    @objc func quitApp() { onQuit() }
    @objc func activityOrClose() {
        if isPinned { close(); return }
        close()
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}

private final class DetailPanel: NSPanel {
    var dismiss: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { dismiss?() }
}
