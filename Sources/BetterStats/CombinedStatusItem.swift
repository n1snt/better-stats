import AppKit
import MonitoringCore

@MainActor
final class CombinedStatusItem: NSObject {
    private final class Section: NSButton {
        let metric: Metric
        let widget: MetricWidget

        init(_ metric: Metric, widget: MetricWidget) {
            self.metric = metric
            self.widget = widget
            super.init(frame: widget.view.bounds)
            title = ""
            isBordered = false
            toolTip = metric.rawValue
            setAccessibilityLabel(metric.rawValue)
            setAccessibilityChildren([])
            autoresizingMask = [.height]
            addSubview(widget.view)
            widget.view.autoresizingMask = [.minYMargin, .maxYMargin]
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        // Keep mouse tracking on the real menu-bar button, including right clicks.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func accessibilityPerformPress() -> Bool { sendAction(action, to: target) }
    }

    let item = NSStatusBar.system.statusItem(withLength: 0)
    private let open: (Metric, NSStatusBarButton) -> Void
    private var sections: [Section] = []

    init(open: @escaping (Metric, NSStatusBarButton) -> Void) {
        self.open = open
        super.init()
        item.autosaveName = "CombinedModules"
        item.button?.toolTip = "Combined modules"
        item.button?.setAccessibilityLabel("Combined modules")
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    func configure(_ widgets: [(Metric, MetricWidget)]) {
        guard let button = item.button else { return }
        let next = widgets.map { metric, widget in
            let section = sections.first { $0.metric == metric } ?? Section(metric, widget: widget)
            if section.superview == nil {
                button.addSubview(section)
                section.target = self
                section.action = #selector(activate(_:))
            }
            section.setAccessibilityValue(widget.view.spokenValue)
            return section
        }
        for old in sections where !next.contains(old) { old.removeFromSuperview() }
        sections = next
        button.setAccessibilityChildren(next)
        layout()
    }

    func refresh(_ metric: Metric) {
        guard let section = sections.first(where: { $0.metric == metric }) else { return }
        section.setAccessibilityValue(section.widget.view.spokenValue)
        if section.frame.width != section.widget.width { layout() }
    }

    private func layout() {
        guard let button = item.button else { return }
        var x: CGFloat = 0
        for section in sections {
            let view = section.widget.view
            let frame = NSRect(x: x, y: 0, width: section.widget.width, height: button.bounds.height)
            if section.frame != frame { section.frame = frame }
            let origin = NSPoint(x: 0, y: ((frame.height - view.frame.height) / 2).rounded())
            if view.frame.origin != origin { view.setFrameOrigin(origin) }
            x = frame.maxX
        }
        if item.length != x { item.length = x }
    }

    @objc private func activate(_ section: Section) {
        if let button = item.button, sections.contains(section) { open(section.metric, button) }
    }

    @objc private func clicked(_ button: NSStatusBarButton) {
        if let event = NSApp.currentEvent, [.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp].contains(event.type),
           let window = button.window {
            let point = event.window === window ? event.locationInWindow : window.convertPoint(fromScreen: NSEvent.mouseLocation)
            activate(atX: button.convert(point, from: nil).x)
        } else {
            // Keyboard and VoiceOver activation of the parent have no mouse coordinate.
            keyboardMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.isFlipped ? button.bounds.maxY : 0), in: button)
        }
    }

    func activate(atX x: CGFloat) {
        if let section = sections.first(where: { $0.frame.minX <= x && x < $0.frame.maxX }) { activate(section) }
    }

    func keyboardMenu() -> NSMenu {
        let menu = NSMenu()
        for section in sections {
            let choice = menu.addItem(withTitle: section.metric.rawValue, action: #selector(NSButton.performClick(_:)), keyEquivalent: "")
            choice.target = section
        }
        return menu
    }
}
