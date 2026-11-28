import AppKit

@MainActor
final class PopupValueRow: NSView {
    private let label = NSTextField(labelWithString: "")
    private let value = PopupValueField(labelWithString: "")
    private var leading: NSLayoutConstraint!
    private var trailing: NSLayoutConstraint!
    private(set) var processID: Int32?
    private(set) var processStart: ProcessStart?
    private var icon: NSImageView?
    private var actions: PopupProcessButton?
    var toggleLock: ((PopupRow) -> Void)?
    private var legend: NSTextField?
    private var legendColor: PopupSummary.Color?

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
        trailing = value.trailingAnchor.constraint(equalTo: trailingAnchor)
        NSLayoutConstraint.activate([
            leading,
            value.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 8),
            trailing,
            value.widthAnchor.constraint(greaterThanOrEqualTo: widthAnchor, multiplier: 0.33),
            value.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.firstBaselineAnchor.constraint(equalTo: value.firstBaselineAnchor)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        if actions != nil, hit === label || hit === icon { return self }
        return hit
    }

    override func mouseDown(with event: NSEvent) {
        guard let row = actions?.row, let toggleLock else { super.mouseDown(with: event); return }
        toggleLock(row)
    }

    func update(_ row: PopupRow, locked: Bool = false) {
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
        if legendColor != row.legendColor {
            legendColor = row.legendColor
            if let color = row.legendColor {
                let dot = legend ?? NSTextField(labelWithString: "●")
                if legend == nil {
                    dot.font = .systemFont(ofSize: 10)
                    dot.setAccessibilityElement(false)
                    dot.translatesAutoresizingMaskIntoConstraints = false
                    addSubview(dot)
                    NSLayoutConstraint.activate([dot.leadingAnchor.constraint(equalTo: leadingAnchor),
                                                 dot.centerYAnchor.constraint(equalTo: centerYAnchor)])
                    legend = dot
                }
                dot.textColor = color.nsColor
                leading.constant = 14
            } else {
                legend?.removeFromSuperview()
                legend = nil
                leading.constant = 0
            }
        }
        if row.processStart != nil, let pid = row.processID {
            if actions == nil {
                let button = PopupProcessButton()
                button.translatesAutoresizingMaskIntoConstraints = false
                addSubview(button)
                NSLayoutConstraint.activate([button.centerYAnchor.constraint(equalTo: centerYAnchor),
                                             button.trailingAnchor.constraint(equalTo: trailingAnchor),
                                             button.widthAnchor.constraint(equalToConstant: 19)])
                button.toggle = { [weak self] in self?.toggleLock?($0) }
                actions = button
                trailing.constant = -22
            }
            let lockChanged = actions?.locked != locked
            if lockChanged { actions?.configure(locked: locked) }
            if actions?.row?.label != row.label || processID != pid || lockChanged {
                let description = "Actions for \(row.label) (PID \(pid))"
                actions?.toolTip = description
                actions?.setAccessibilityLabel(description)
                label.toolTip = "\(row.label) (PID \(pid)) — click to \(locked ? "unlock" : "lock")"
            }
            actions?.row = row
        } else if let actions {
            actions.removeFromSuperview()
            self.actions = nil
            toggleLock = nil
            trailing.constant = 0
        }
        guard processID != row.processID || processStart != row.processStart else { return }
        processID = row.processID
        processStart = row.processStart
        if processID == nil {
            icon?.removeFromSuperview()
            icon = nil
            leading.constant = legend == nil ? 0 : 14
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
