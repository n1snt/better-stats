import AppKit

@MainActor
final class PopupBody: NSView {
    static let width: CGFloat = 264
    override var isFlipped: Bool { true }

    private struct Section {
        let title: NSTextField
        let chart: HistoryView?
        let rows: [(NSTextField, NSTextField)]
    }
    private var sections: [Section] = []

    /// Reuse controls for changing values and labels, including reordered process lists.
    func update(_ model: PopupModel) {
        if sections.count != model.sections.count || zip(sections, model.sections).contains(where: {
            $0.rows.count != $1.rows.count || ($0.chart == nil) != ($1.chart == nil)
        }) {
            rebuild(model)
        }
        for (section, data) in zip(sections, model.sections) {
            if section.title.stringValue != data.title { section.title.stringValue = data.title }
            if let chart = data.chart { section.chart?.update(chart, title: data.title) }
            for ((label, value), row) in zip(section.rows, data.rows) {
                if label.stringValue != row.label { label.stringValue = row.label }
                let text = row.value ?? "—"
                if value.stringValue != text { value.stringValue = text }
                if value.accessibilityLabel() != row.label { value.setAccessibilityLabel(row.label) }
            }
        }
    }

    private func rebuild(_ model: PopupModel) {
        subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 0
        func place(_ view: NSView, height: CGFloat) {
            view.frame = NSRect(x: 0, y: y, width: Self.width, height: height)
            addSubview(view)
            y += height
        }
        sections = model.sections.map { data in
            let title = NSTextField(labelWithString: data.title)
            title.font = .systemFont(ofSize: 11)
            title.textColor = .secondaryLabelColor
            title.setContentHuggingPriority(.required, for: .horizontal)
            let left = NSBox(), right = NSBox()
            for line in [left, right] { line.boxType = .separator }
            let header = NSStackView(views: [left, title, right])
            header.spacing = 8
            left.widthAnchor.constraint(equalTo: right.widthAnchor).isActive = true
            place(header, height: 30)

            let chart = data.chart.map { _ in HistoryView() }
            if let chart { place(chart, height: 70) }
            let rows = data.rows.map { row in
                let label = NSTextField(labelWithString: row.label)
                label.font = .systemFont(ofSize: 12)
                label.textColor = .secondaryLabelColor
                let value = PopupValueField(labelWithString: "")
                value.font = .systemFont(ofSize: 13, weight: .medium)
                value.alignment = userInterfaceLayoutDirection == .rightToLeft ? .left : .right
                value.isSelectable = true
                label.lineBreakMode = .byTruncatingTail
                value.lineBreakMode = .byTruncatingMiddle
                let pair = NSStackView(views: [label, value])
                pair.spacing = 4
                label.setContentHuggingPriority(.defaultLow, for: .horizontal)
                value.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
                label.widthAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true
                place(pair, height: 22)
                return (label, value)
            }
            return Section(title: title, chart: chart, rows: rows)
        }
        setFrameSize(NSSize(width: Self.width, height: y))
    }
}

private final class PopupValueField: NSTextField {
    override func accessibilityValue() -> String? {
        stringValue == "—" ? "Unavailable" : stringValue
    }
}
