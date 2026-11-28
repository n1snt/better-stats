import AppKit

@MainActor
final class PopupSummaryView: NSView {
    private let ring = UsageRing()
    private var rows: [DetailRow] = []
    private var previous: PopupSummary?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(ring)
        ring.setAccessibilityElement(true)
        ring.setAccessibilityRole(.image)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(_ summary: PopupSummary) {
        guard summary != previous else { return }
        if summary.usage != previous?.usage || summary.segments != previous?.segments ||
            summary.title != previous?.title || summary.remainingColor != previous?.remainingColor {
            ring.summary = summary
        }
        if rows.count != summary.details.count {
            rows.forEach { $0.removeFromSuperview() }
            rows = summary.details.map { _ in DetailRow() }
            rows.forEach { addSubview($0) }
            needsLayout = true
        }
        for (row, detail) in zip(rows, summary.details) { row.update(detail) }
        previous = summary
    }

    override func layout() {
        super.layout()
        let half = bounds.width / 2
        ring.frame = NSRect(x: 4, y: 8, width: max(0, half - 8), height: max(0, bounds.height - 16))
        let pitch = min(28, bounds.height / CGFloat(max(1, rows.count)))
        var y = bounds.midY + pitch * CGFloat(rows.count) / 2
        for row in rows {
            y -= pitch
            row.frame = NSRect(x: half + 4, y: y, width: max(0, half - 12), height: pitch)
        }
    }
}

@MainActor
private final class DetailRow: NSView {
    private let image = NSImageView(), label = NSTextField(labelWithString: ""), value = NSTextField(labelWithString: "")
    private var detail: PopupSummary.Detail?

    override init(frame: NSRect) {
        super.init(frame: frame)
        image.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        image.contentTintColor = .secondaryLabelColor
        label.font = .preferredFont(forTextStyle: .caption2)
        label.textColor = .secondaryLabelColor
        value.font = .systemFont(ofSize: 12, weight: .semibold)
        for field in [label, value] { field.lineBreakMode = .byTruncatingTail }
        [image, label, value].forEach { addSubview($0); $0.setAccessibilityElement(false) }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(_ next: PopupSummary.Detail) {
        guard detail != next else { return }
        if next.symbol != detail?.symbol {
            image.image = NSImage(systemSymbolName: next.symbol, accessibilityDescription: nil)
        }
        label.stringValue = next.label
        value.stringValue = next.value ?? "—"
        setAccessibilityLabel(next.label)
        setAccessibilityValue(next.value ?? "Unavailable")
        toolTip = "\(next.label): \(next.value ?? "Unavailable")"
        detail = next
    }

    override func layout() {
        super.layout()
        image.frame = NSRect(x: 0, y: bounds.midY - 9, width: 17, height: 18)
        let width = max(0, bounds.width - 23)
        value.frame = NSRect(x: 23, y: bounds.midY - 2, width: width, height: 16)
        label.frame = NSRect(x: 23, y: bounds.midY - 14, width: width, height: 13)
    }
}

@MainActor
private final class UsageRing: NSView {
    private var text = "—"
    var summary: PopupSummary? {
        didSet {
            guard let summary else { return }
            text = summary.usage.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
            let spoken = summary.usage == nil ? "Unavailable" : text
            setAccessibilityLabel(summary.title)
            setAccessibilityValue(spoken)
            toolTip = "\(summary.title): \(spoken)"
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius = (min(bounds.width, bounds.height) - 10) / 2
        guard radius > 0, let summary else { return }
        if let usage = summary.usage {
            let track = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                    width: 2 * radius, height: 2 * radius))
            track.lineWidth = 10
            summary.remainingColor.nsColor.withAlphaComponent(0.5).setStroke()
            track.stroke()
            var start = 90.0
            let segments = summary.segments.isEmpty ? [.init(usage, .blue)] : summary.segments
            for segment in segments where segment.fraction > 0 {
                let end = start - 360 * segment.fraction
                let arc = NSBezierPath()
                arc.appendArc(withCenter: center, radius: radius, startAngle: start, endAngle: end, clockwise: true)
                arc.lineWidth = 10
                arc.lineCapStyle = .round
                segment.color.nsColor.setStroke()
                arc.stroke()
                start = end
            }
        }
        let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 16),
                                                                  .foregroundColor: NSColor.labelColor])
        let size = string.size()
        string.draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
    }
}

extension PopupSummary.Color {
    var nsColor: NSColor {
        switch self {
        case .blue: .systemBlue
        case .red: .systemRed
        case .orange: .systemOrange
        case .pink: .systemPink
        case .purple: .systemPurple
        case .green: .systemGreen
        case .gray: .systemGray
        case .yellow: .systemYellow
        case .teal: .systemTeal
        case .indigo: .systemIndigo
        case .lightGray: .lightGray
        case .accent: .controlAccentColor
        case .monochrome: .labelColor
        }
    }
}
