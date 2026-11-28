import AppKit
import MonitoringCore

@MainActor
final class CombinedSummaryPopover: NSPopover {
    private final class List: NSView { override var isFlipped: Bool { true } }
    private let list = List()
    private let scroll = NSScrollView()
    private let heightLimit: CGFloat
    private let settings: () -> Void
    private let open: (Metric) -> Void
    private(set) var rows: [CombinedSummaryRow] = []

    init(order: [Metric], reading: (Metric) -> CombinedSummaryReading, heightLimit: CGFloat,
         settings: @escaping () -> Void, open: @escaping (Metric) -> Void) {
        self.heightLimit = heightLimit
        self.settings = settings
        self.open = open
        super.init()
        behavior = .transient
        animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let controller = NSViewController()
        let surface = List(frame: NSRect(x: 0, y: 0, width: 388, height: 48))
        controller.view = surface
        contentViewController = controller
        let title = NSTextField(labelWithString: "Combined summary")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.setAccessibilityRole(NSAccessibility.Role(rawValue: "AXHeading"))
        title.frame = NSRect(x: 16, y: 15, width: 260, height: 21)
        surface.addSubview(title)
        let gear = NSButton(image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)!,
                            target: self, action: #selector(openSettings))
        gear.isBordered = false
        gear.contentTintColor = .secondaryLabelColor
        gear.setAccessibilityLabel("Open General Settings")
        gear.toolTip = "Open General Settings"
        gear.frame = NSRect(x: surface.bounds.width - 44, y: 8, width: 32, height: 32)
        gear.autoresizingMask = [.minXMargin]
        surface.addSubview(gear)
        let divider = NSBox()
        divider.boxType = .separator
        divider.frame = NSRect(x: 12, y: 47, width: surface.bounds.width - 24, height: 1)
        surface.addSubview(divider)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = false
        scroll.documentView = list
        surface.addSubview(scroll)
        configure(order, reading: reading)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ order: [Metric], reading: (Metric) -> CombinedSummaryReading) {
        if rows.map(\.metric) != order {
            let previous = rows
            for row in previous where !order.contains(row.metric) { row.removeFromSuperview() }
            rows = order.map { metric in
                if let existing = previous.first(where: { $0.metric == metric }) { return existing }
                let row = CombinedSummaryRow(metric)
                row.target = self
                row.action = #selector(activate(_:))
                list.addSubview(row)
                return row
            }
            let height = CGFloat(rows.count) * CombinedSummaryRow.height
            contentSize = NSSize(width: 388, height: min(heightLimit, 52 + height))
            scroll.frame = NSRect(x: 0, y: 48, width: contentSize.width, height: max(0, contentSize.height - 52))
            list.setFrameSize(NSSize(width: scroll.contentSize.width, height: height))
            for (index, row) in rows.enumerated() {
                row.frame = NSRect(x: 6, y: CGFloat(index) * CombinedSummaryRow.height,
                                   width: list.bounds.width - 12, height: CombinedSummaryRow.height)
                row.nextKeyView = index + 1 < rows.count ? rows[index + 1] : nil
            }
            list.setAccessibilityChildren(rows)
        }
        for row in rows { row.update(reading(row.metric)) }
    }

    func update(_ metric: Metric, value: CombinedSummaryReading) {
        rows.first { $0.metric == metric }?.update(value)
    }

    @objc private func activate(_ row: CombinedSummaryRow) { open(row.metric) }
    @objc private func openSettings() { settings() }
}
