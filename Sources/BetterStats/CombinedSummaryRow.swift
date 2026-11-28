import AppKit
import MonitoringCore
import SettingsUI

/// One native button per module; a changing sample never lays out the other rows.
@MainActor
final class CombinedSummaryRow: NSButton {
    static let height: CGFloat = 72
    let metric: Metric
    private(set) var reading: CombinedSummaryReading
    private let tint: NSColor
    private let symbol: NSImage?
    private var detail = ""
    private var hovered = false
    override var isFlipped: Bool { true }

    init(_ metric: Metric) {
        self.metric = metric
        reading = CombinedSummaryReading(nil, widget: nil, history: nil)
        let identity = metric.settingsIdentity
        tint = NSColor(identity.color)
        symbol = NSImage(systemSymbolName: identity.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [tint]))
        super.init(frame: .zero)
        title = ""
        isBordered = false
        setAccessibilityLabel(metric.rawValue)
        setAccessibilityHelp("Open module details")
        setAccessibilityValue(reading.value)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func update(_ next: CombinedSummaryReading) {
        guard next != reading else { return }
        if next.details != reading.details {
            let split = next.details.count > 3 ? (next.details.count + 1) / 2 : next.details.count
            detail = [next.details.prefix(split), next.details.dropFirst(split)].filter { !$0.isEmpty }
                .map { $0.joined(separator: "   ·   ") }.joined(separator: "\n")
        }
        if next.value != reading.value || next.details != reading.details {
            let description = ([next.value] + next.details).joined(separator: ", ")
            toolTip = description
            setAccessibilityValue(description)
        }
        reading = next
        needsDisplay = true
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        if hovered || isHighlighted {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.11 : 0.055).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 3), xRadius: 8, yRadius: 8).fill()
        }
        let center = NSPoint(x: 26, y: bounds.midY)
        let ring = NSBezierPath(ovalIn: NSRect(x: center.x - 18, y: center.y - 18, width: 36, height: 36))
        tint.withAlphaComponent(0.08).setFill()
        ring.fill()
        tint.withAlphaComponent(0.23).setStroke()
        ring.lineWidth = 2.5
        ring.stroke()
        if let fraction = reading.fraction, fraction > 0 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: 18, startAngle: -90, endAngle: -90 + 360 * fraction)
            arc.lineWidth = 2.5
            arc.lineCapStyle = .round
            tint.setStroke()
            arc.stroke()
        }
        if let symbol {
            let scale = 18 / max(1, max(symbol.size.width, symbol.size.height))
            let size = NSSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
            symbol.draw(in: NSRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height),
                        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        func text(_ string: String, rect: NSRect, font: NSFont, color: NSColor, alignment: NSTextAlignment = .left) {
            let style = NSMutableParagraphStyle()
            style.alignment = alignment
            style.lineBreakMode = .byTruncatingTail
            (string as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
        }
        let top: CGFloat = detail.isEmpty ? 23 : 10
        let left: CGFloat = 57, right = w - 24
        text(metric.rawValue, rect: NSRect(x: left, y: top, width: 64, height: 22),
             font: .systemFont(ofSize: 14, weight: .semibold), color: .labelColor)
        let plot = NSRect(x: left + 68, y: top + 2, width: 70, height: 16)
        drawPlot(in: plot)
        let valueLeft = reading.cores.isEmpty && reading.trend.isEmpty ? left + 66 : plot.maxX + 6
        text(reading.value, rect: NSRect(x: valueLeft, y: top, width: right - valueLeft, height: 22),
             font: .monospacedDigitSystemFont(ofSize: 15, weight: .medium),
             color: reading.value == "Unavailable" ? .secondaryLabelColor : .labelColor, alignment: .right)
        text(detail, rect: NSRect(x: left, y: top + 23, width: right - left, height: 32),
             font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
        let chevron = NSBezierPath()
        chevron.move(to: NSPoint(x: w - 14, y: center.y - 3))
        chevron.line(to: NSPoint(x: w - 11, y: center.y))
        chevron.line(to: NSPoint(x: w - 14, y: center.y + 3))
        NSColor.tertiaryLabelColor.setStroke()
        chevron.stroke()
    }

    private func drawPlot(in rect: NSRect) {
        if !reading.cores.isEmpty {
            let width = rect.width / CGFloat(reading.cores.count)
            tint.setFill()
            for (index, core) in reading.cores.enumerated() {
                guard let core, (0...1).contains(core) else { continue }
                let height = max(1, rect.height * core)
                NSRect(x: rect.minX + CGFloat(index) * width, y: rect.maxY - height, width: width * 0.76, height: height).fill()
            }
        } else if !reading.trend.isEmpty {
            var low = 0.0, high = 0.0
            for series in [reading.trend, reading.outbound] {
                for case let value? in series where value.isFinite { low = min(low, value); high = max(high, value) }
            }
            func trace(_ samples: [Double?], color: NSColor) {
                guard !samples.isEmpty else { return }
                let path = NSBezierPath()
                var joined = false
                for (i, sample) in samples.enumerated() {
                    guard let sample, sample.isFinite else { joined = false; continue }
                    let point = NSPoint(x: rect.minX + CGFloat(i) * rect.width / CGFloat(max(1, samples.count - 1)),
                                        y: rect.maxY - (sample - low) / max(high - low, 1) * rect.height)
                    if joined { path.line(to: point) }
                    else { path.move(to: point); path.relativeLine(to: NSPoint(x: 0.1, y: 0)) }
                    joined = true
                }
                color.setStroke()
                path.lineWidth = 1.5
                path.lineCapStyle = .round
                path.stroke()
            }
            trace(reading.outbound, color: .systemOrange)
            trace(reading.trend, color: tint)
        }
    }
}
