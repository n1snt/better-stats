import AppKit

@MainActor
final class PopupValueRow: NSView {
    private let label = NSTextField(labelWithString: "")
    private let value = PopupValueField(labelWithString: "")
    private var leading: NSLayoutConstraint!
    private(set) var processID: Int32?
    private var icon: NSImageView?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        value.font = .systemFont(ofSize: 13, weight: .medium)
        value.alignment = userInterfaceLayoutDirection == .rightToLeft ? .left : .right
        value.isSelectable = true
        value.lineBreakMode = .byTruncatingMiddle
        for field in [label, value] {
            field.translatesAutoresizingMaskIntoConstraints = false
            field.maximumNumberOfLines = 1
            addSubview(field)
        }
        // A short label stays readable beside an address; a long process name gives way to its value.
        label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leading = label.leadingAnchor.constraint(equalTo: leadingAnchor)
        NSLayoutConstraint.activate([
            leading,
            value.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 8),
            value.trailingAnchor.constraint(equalTo: trailingAnchor),
            value.widthAnchor.constraint(greaterThanOrEqualTo: widthAnchor, multiplier: 0.33),
            value.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.firstBaselineAnchor.constraint(equalTo: value.firstBaselineAnchor)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(_ row: PopupRow) {
        if label.stringValue != row.label {
            label.stringValue = row.label
            label.toolTip = row.label
            value.setAccessibilityLabel(row.label)
        }
        let text = row.value ?? "—"
        if value.stringValue != text {
            value.stringValue = text
            value.toolTip = row.value
        }
        guard processID != row.processID else { return }
        processID = row.processID
        if processID == nil {
            icon?.removeFromSuperview()
            icon = nil
            leading.constant = 0
        } else if icon == nil {
            let image = NSImageView()
            image.setAccessibilityElement(false)
            image.imageScaling = .scaleProportionallyUpOrDown
            image.translatesAutoresizingMaskIntoConstraints = false
            addSubview(image)
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: leadingAnchor),
                image.centerYAnchor.constraint(equalTo: centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: 12),
                image.heightAnchor.constraint(equalToConstant: 12)
            ])
            leading.constant = 16
            icon = image
        }
    }

    func setIcon(_ image: NSImage?) {
        if icon?.image !== image { icon?.image = image }
    }
}

private final class PopupValueField: NSTextField {
    override func accessibilityValue() -> String? {
        stringValue == "—" ? "Unavailable" : stringValue
    }
}
