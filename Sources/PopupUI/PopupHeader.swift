import AppKit

@MainActor
final class PopupHeader: NSView {
    let activity = NSButton(), pin = NSButton()
    private let title = NSTextField(labelWithString: "")
    var pinBeforeDragging: (() -> Void)?
    private var dragStart: NSEvent?

    init(title: String, target: PopupController, width: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 42))
        let settings = NSButton(), quit = NSButton()
        func button(_ button: NSButton, x: CGFloat, symbol: String, label: String, action: Selector) {
            button.frame = NSRect(x: x, y: 6, width: 28, height: 30)
            button.isBordered = false
            button.contentTintColor = .secondaryLabelColor
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            button.imagePosition = .imageOnly
            button.toolTip = label
            button.setAccessibilityLabel(label)
            button.action = action
            button.target = target
            addSubview(button)
        }
        button(activity, x: 4, symbol: "chart.bar.fill", label: "Open Activity Monitor", action: #selector(PopupController.activityOrClose))
        button(pin, x: 32, symbol: "pin", label: "Pin popup", action: #selector(PopupController.togglePin))
        button(settings, x: width - 60, symbol: "command", label: "Open settings", action: #selector(PopupController.openSettings))
        button(quit, x: width - 32, symbol: "power", label: "Quit Better Stats", action: #selector(PopupController.quitApp))
        self.title.stringValue = title
        self.title.font = .systemFont(ofSize: 16)
        self.title.alignment = .center
        self.title.frame = NSRect(x: 60, y: 10, width: width - 120, height: 22)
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
