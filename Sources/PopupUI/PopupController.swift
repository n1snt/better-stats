import AppKit
import MonitoringCore

@MainActor
public final class PopupController: NSObject, NSWindowDelegate {
    private let defaults: UserDefaults
    private var preferences: PopupPreferences
    private var title: String { preferences.metric.rawValue }
    private let onSettings: () -> Void
    private let onVisibilityChanged: (Bool) -> Void
    private var model = PopupModel(sections: [])
    private var panel: DetailPanel?
    private var header: PopupHeader?
    private var headerSurface: NSView?
    private var body: PopupBody?
    private var scroll: NSScrollView?
    private static var chromeHeight: CGFloat { PopupHeader.height + 3 * PopupBody.gutter }
    var reduceMotion = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    public private(set) var isPinned = false
    public var isVisible: Bool { panel != nil }

    public init(metric: Metric, defaults: UserDefaults = .standard, onSettings: @escaping () -> Void,
                onVisibilityChanged: @escaping (Bool) -> Void = { _ in }) {
        self.defaults = defaults
        self.preferences = PopupPreferences(metric, defaults: defaults)
        self.onSettings = onSettings
        self.onVisibilityChanged = onVisibilityChanged
    }

    public func update(_ model: PopupModel) {
        self.model = model
        render()
    }

    /// Reapply settings to the last snapshot. This never invokes a reader or appends history.
    public func refreshPreferences() {
        let next = PopupPreferences(preferences.metric, defaults: defaults)
        guard next != preferences else { return }
        let pinChanged = preferences.openPinned != next.openPinned
        preferences = next
        if pinChanged && isVisible { setPinned(next.openPinned) }
        render()
    }

    private func render() {
        guard let panel, let body else { return }
        let height = body.frame.height
        body.update(model.applying(preferences))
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
        let width = min(PopupBody.width, screen.visibleFrame.width)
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
        surface.material = .popover
        surface.blendingMode = .behindWindow
        surface.state = .active
        surface.wantsLayer = true
        surface.layer?.cornerCurve = .continuous
        surface.layer?.cornerRadius = 12
        surface.layer?.masksToBounds = true
        panel.contentView = surface
        let header = PopupHeader(title: title, target: self, width: width - 2 * PopupBody.gutter)
        header.pinBeforeDragging = { [weak self] in self?.setPinned(true) }
        self.header = header
        setPinned(preferences.openPinned)
        let headerSurface: NSView
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: header.frame)
            glass.style = .regular
            glass.cornerRadius = PopupHeader.height / 2
            glass.contentView = header
            headerSurface = glass
        } else {
            headerSurface = header
        }
        self.headerSurface = headerSurface
        surface.addSubview(headerSurface)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        surface.addSubview(scroll)
        let body = PopupBody()
        body.update(model.applying(preferences))
        scroll.documentView = body
        self.scroll = scroll
        self.body = body
        layout(at: NSPoint(x: rect.midX, y: rect.minY - 3), in: screen.visibleFrame)
        body.scroll(.zero)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updateLoadingMotion(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        panel.present(animated: !reduceMotion())
        updateLoadingMotion()
        onVisibilityChanged(true)
    }

    public func close() {
        guard let panel else { return }
        NSWorkspace.shared.notificationCenter.removeObserver(self,
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        body?.loadingAnimationsEnabled = false
        panel.delegate = nil
        self.panel = nil
        panel.dismiss = nil
        header = nil
        headerSurface = nil
        body = nil
        scroll = nil
        isPinned = false
        panel.retire(animated: !reduceMotion())
        onVisibilityChanged(false)
    }

    public func windowDidResignKey(_ notification: Notification) {
        if !isPinned { close() }
    }

    public func windowDidChangeOcclusionState(_ notification: Notification) {
        updateLoadingMotion()
    }

    @objc private func updateLoadingMotion(_ notification: Notification? = nil) {
        body?.loadingAnimationsEnabled = panel?.occlusionState.contains(.visible) == true && !reduceMotion()
    }

    private func layout(at anchor: NSPoint, in screen: NSRect) {
        guard let panel, let headerSurface, let body, let scroll else { return }
        let frame = Self.frame(at: anchor, bodyHeight: body.frame.height, screen: screen)
        panel.setFrame(frame, display: false)
        let margin = PopupBody.gutter
        headerSurface.setFrameOrigin(NSPoint(x: margin, y: frame.height - margin - PopupHeader.height))
        scroll.frame = NSRect(x: 0, y: margin, width: frame.width,
                              height: max(0, frame.height - Self.chromeHeight))
        body.setFrameSize(NSSize(width: scroll.contentSize.width, height: body.frame.height))
    }

    static func frame(at anchor: NSPoint, bodyHeight: CGFloat, screen: NSRect) -> NSRect {
        let width = min(PopupBody.width, screen.width)
        let height = min(bodyHeight + chromeHeight, screen.height)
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
    @objc func activityOrClose() {
        if isPinned { close(); return }
        close()
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}
