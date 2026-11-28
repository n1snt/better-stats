import AppKit
import MonitoringCore

@MainActor
final class CombinedStatusItem: NSObject, NSPopoverDelegate {
    private final class Section: NSButton {
        let metric: Metric
        let widget: MetricWidget

        init(_ metric: Metric, widget: MetricWidget) {
            self.metric = metric
            self.widget = widget
            super.init(frame: widget.view.bounds)
            title = ""
            isBordered = false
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
    private let summaryValue: (Metric) -> CombinedSummaryReading
    private let settings: () -> Void
    private let defaults: UserDefaults
    private var preferences: CombinedPreferences
    private var enabled: [Metric] = []
    private var sections: [Section] = []
    private var separators: [NSView] = []
    private(set) var summary: CombinedSummaryPopover?

    init(defaults: UserDefaults = .standard, open: @escaping (Metric, NSStatusBarButton) -> Void,
         settings: @escaping () -> Void, summaryValue: @escaping (Metric) -> CombinedSummaryReading) {
        self.defaults = defaults
        preferences = CombinedPreferences(defaults)
        self.open = open
        self.settings = settings
        self.summaryValue = summaryValue
        super.init()
        item.autosaveName = "CombinedModules"
        // AppKit needs a button image to mirror our custom widgets onto inactive menu bars.
        item.button?.image = NSImage(size: NSSize(width: 1, height: NSStatusBar.system.thickness))
        item.button?.heightAnchor.constraint(equalToConstant: NSStatusBar.system.thickness).isActive = true
        item.button?.toolTip = "Combined modules"
        item.button?.setAccessibilityLabel("Combined modules")
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: CombinedPreferences.changed, object: nil)
    }

    func configure(_ widgets: [(Metric, MetricWidget, String)], enabled: [Metric]) {
        guard let button = item.button else { return }
        self.enabled = enabled
        let next = widgets.map { metric, widget, label in
            let section = sections.first { $0.widget === widget } ?? Section(metric, widget: widget)
            if section.superview == nil {
                button.addSubview(section)
                section.target = self
                section.action = #selector(activate(_:))
            }
            section.toolTip = label
            section.setAccessibilityLabel(label)
            section.setAccessibilityValue(widget.view.spokenValue)
            return section
        }
        for old in sections where !next.contains(old) { old.removeFromSuperview() }
        sections = next
        reload()
    }

    @objc private func reload() {
        preferences = CombinedPreferences(defaults)
        let order = preferences.ordered(enabled)
        sections = order.flatMap { metric in sections.filter { $0.metric == metric } }
        item.button?.setAccessibilityChildren(sections)
        layout()
        if !summaryEnabled { closeSummary() }
        if let summary {
            summary.configure(order, reading: summaryValue)
        }
    }

    func refresh(_ metric: Metric) {
        var resized = false
        for section in sections where section.metric == metric {
            section.setAccessibilityValue(section.widget.view.spokenValue)
            if section.frame.width != section.widget.width { resized = true }
        }
        if resized { layout() }
    }

    private func layout() {
        guard let button = item.button else { return }
        var x: CGFloat = 0
        var previous: Metric?, lines = 0
        for section in sections {
            if let previous, previous != section.metric {
                x += CGFloat(preferences.spacing)
                if preferences.separator {
                    if lines == separators.count {
                        let line = CombinedSeparator()
                        line.autoresizingMask = [.height]
                        button.addSubview(line)
                        separators.append(line)
                    }
                    separators[lines].frame = NSRect(x: x + 1, y: 3, width: 1, height: max(0, button.bounds.height - 6))
                    lines += 1
                    x += CGFloat(3 + preferences.spacing)
                }
            }
            previous = section.metric
            let view = section.widget.view
            let frame = NSRect(x: x, y: 0, width: section.widget.width, height: button.bounds.height)
            if section.frame != frame { section.frame = frame }
            let origin = NSPoint(x: 0, y: ((frame.height - view.frame.height) / 2).rounded())
            if view.frame.origin != origin { view.setFrameOrigin(origin) }
            x = frame.maxX
        }
        while separators.count > lines { separators.removeLast().removeFromSuperview() }
        if item.length != x { item.length = x }
    }

    @objc private func activate(_ section: Section) {
        if sections.contains(section) { openDetail(section.metric) }
    }

    private func openDetail(_ metric: Metric) {
        closeSummary()
        if let button = item.button { open(metric, button) }
    }

    @objc private func clicked(_ button: NSStatusBarButton) {
        if let event = NSApp.currentEvent, [.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp].contains(event.type),
           let window = button.window {
            let point = event.window === window ? event.locationInWindow : window.convertPoint(fromScreen: NSEvent.mouseLocation)
            let flags = event.type == .leftMouseDown || event.type == .leftMouseUp ? event.modifierFlags : []
            activate(atX: button.convert(point, from: nil).x, modifiers: flags)
        } else if preferences.summary {
            toggleSummary()
        } else {
            // Keyboard and VoiceOver activation of the parent have no mouse coordinate.
            keyboardMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.isFlipped ? button.bounds.maxY : 0), in: button)
        }
    }

    func activate(atX x: CGFloat, modifiers: NSEvent.ModifierFlags = []) {
        if opensSummary(modifiers) { toggleSummary(); return }
        guard x >= 0, x < item.length else { return }
        if let section = sections.last(where: { $0.frame.minX <= x }) { activate(section) }
    }

    private func opensSummary(_ flags: NSEvent.ModifierFlags) -> Bool {
        let required: NSEvent.ModifierFlags = switch preferences.modifier {
        case .off: []
        case .option: .option
        case .shift: .shift
        case .optionShift: [.option, .shift]
        }
        let alternate = !required.isEmpty && flags.contains(required) && flags.isDisjoint(with: [.control, .command])
        return preferences.summary != alternate
    }

    private var summaryEnabled: Bool { preferences.summary || preferences.modifier != .off }

    @objc private func toggleSummary() {
        if summary != nil { closeSummary(); return }
        guard let button = item.button, let screen = button.window?.screen else { return }
        let popup = CombinedSummaryPopover(order: preferences.ordered(enabled), reading: summaryValue,
                                           heightLimit: min(540, screen.visibleFrame.height - 20),
                                           settings: { [weak self] in self?.closeSummary(); self?.settings() },
                                           open: { [weak self] in self?.openDetail($0) })
        summary = popup
        popup.delegate = self
        popup.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if !popup.isShown { closeSummary() }
    }

    func updateSummary(_ metric: Metric) {
        guard let summary else { return }
        summary.update(metric, value: summaryValue(metric))
    }

    func closeSummary() {
        summary?.delegate = nil
        summary?.close()
        summary = nil
    }

    func popoverDidClose(_ notification: Notification) {
        if notification.object as? NSPopover === summary { summary = nil }
    }

    func keyboardMenu() -> NSMenu {
        let menu = NSMenu()
        if summaryEnabled {
            menu.addItem(withTitle: "Combined summary", action: #selector(toggleSummary), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        for section in sections {
            let choice = menu.addItem(withTitle: section.toolTip ?? section.metric.rawValue,
                                      action: #selector(NSButton.performClick(_:)), keyEquivalent: "")
            choice.target = section
        }
        return menu
    }
}

private final class CombinedSeparator: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.setFill()
        bounds.fill()
    }
}
