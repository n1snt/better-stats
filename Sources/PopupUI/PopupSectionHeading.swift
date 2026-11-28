import AppKit

@MainActor
final class PopupSectionHeading: NSView {
    private let title = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.textColor = .labelColor
        title.lineBreakMode = .byTruncatingTail
        title.maximumNumberOfLines = 1
        addSubview(title)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(_ text: String) {
        guard title.stringValue != text else { return }
        title.stringValue = text
        title.toolTip = text
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let height = title.fittingSize.height
        title.frame = NSRect(x: 4, y: floor((bounds.height - height) / 2),
                             width: max(0, bounds.width - 8), height: height)
    }
}
