import AppKit

@MainActor
final class PopupLoadingView: NSView {
    var reservedRows = 1
    private let indicator = NSProgressIndicator()
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        indicator.style = .spinning
        indicator.controlSize = .small
        indicator.isIndeterminate = true
        indicator.isDisplayedWhenStopped = false
        indicator.setAccessibilityElement(false)
        indicator.sizeToFit()
        indicator.isHidden = true
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        let stack = NSStackView(views: [indicator, label])
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(message: String) {
        guard label.stringValue != message else { return }
        label.stringValue = message
        label.toolTip = message
    }

    func setAnimating(_ animate: Bool) {
        if animate {
            indicator.isHidden = false
            indicator.startAnimation(nil)
        } else {
            indicator.stopAnimation(nil)
            indicator.isHidden = true
        }
    }
}
