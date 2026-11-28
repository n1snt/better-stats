import AppKit

@MainActor
final class PopupHeader: NSView {
    static let height: CGFloat = 42
    let activity = NSButton(), pin = NSButton()
    private let title = NSTextField(labelWithString: "")
    var pinBeforeDragging: (() -> Void)?
    private var dragStart: NSEvent?

    init(title: String, target: PopupController, width: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.height))
        let settings = NSButton()
        func button(_ button: NSButton, x: CGFloat, symbol: String, label: String, action: Selector) {
            button.frame = NSRect(x: x, y: 0, width: 32, height: Self.height)
            button.isBordered = false
            button.contentTintColor = .secondaryLabelColor
            button.symbolConfiguration = .init(pointSize: 14, weight: .regular)
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            button.imagePosition = .imageOnly
            button.toolTip = label
            button.setAccessibilityLabel(label)
            button.action = action
            button.target = target
            addSubview(button)
        }
        button(activity, x: 4, symbol: "chart.bar.fill", label: "Open Activity Monitor", action: #selector(PopupController.activityOrClose))
        button(pin, x: activity.frame.maxX, symbol: "pin", label: "Pin popup", action: #selector(PopupController.togglePin))
        button(settings, x: width - 36, symbol: "gearshape", label: "Open settings", action: #selector(PopupController.openSettings))
        settings.autoresizingMask = [.minXMargin]
        self.title.stringValue = title
        self.title.font = .systemFont(ofSize: 16)
        self.title.alignment = .center
        self.title.lineBreakMode = .byTruncatingTail
        self.title.maximumNumberOfLines = 1
        let titleHeight = ceil(self.title.intrinsicContentSize.height)
        let titleInset = pin.frame.maxX + 4
        self.title.frame = NSRect(x: titleInset, y: floor((Self.height - titleHeight) / 2),
                                  width: max(0, width - 2 * titleInset), height: titleHeight)
        self.title.autoresizingMask = [.width]
        addSubview(self.title)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func setPinned(_ pinned: Bool) {
        let label = pinned ? "Close popup" : "Open Activity Monitor"
        activity.image = NSImage(systemSymbolName: pinned ? "xmark.circle.fill" : "chart.bar.fill", accessibilityDescription: label)
        activity.setAccessibilityLabel(label)
        activity.toolTip = label
        let pinLabel = pinned ? "Unpin popup" : "Pin popup"
        pin.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin", accessibilityDescription: pinLabel)
        pin.setAccessibilityLabel(pinLabel)
        pin.toolTip = pinLabel
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === title ? self : hit
    }

    override func mouseDown(with event: NSEvent) { dragStart = event }
    override func mouseUp(with event: NSEvent) { dragStart = nil }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        dragStart = nil
        pinBeforeDragging?()
        window?.performDrag(with: start)
    }
}
