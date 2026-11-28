import AppKit

@MainActor
public final class HistoryView: NSView {
    private var chart: PopupChart?

    public func update(_ chart: PopupChart, title: String) {
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(title)
        guard self.chart != chart else { return }
        self.chart = chart
        let value = chart.samples.last.flatMap { $0 }.map {
            $0.formatted(.number.precision(.fractionLength(0...2))) + chart.unit
        }
        setAccessibilityValue(value ?? "Unavailable")
        needsDisplay = true
    }

    public override func draw(_ dirtyRect: NSRect) {
        let area = bounds.insetBy(dx: 1, dy: 1)
        NSColor.lightGray.withAlphaComponent(0.1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        guard let chart, area.width > 0, area.height > 0 else { return }
        guard let range = chart.plotRange else { return }
        let step = area.width / CGFloat(max(1, chart.capacity - 1))
        let path = NSBezierPath()
        chart.color.nsColor.set()
        var connected = false
        for (index, value) in chart.samples.enumerated() {
            guard let value else { connected = false; continue }
            let fraction = chart.heightFraction(value, in: range)
            let x = area.maxX - CGFloat(chart.samples.count - 1 - index) * step
            let y = area.minY + fraction * area.height
            let point = NSPoint(x: x, y: y)
            if connected {
                path.line(to: point)
            } else {
                path.move(to: point)
                NSBezierPath(ovalIn: NSRect(x: x - 1, y: y - 1, width: 2, height: 2)).fill()
            }
            connected = true
        }
        path.stroke()
    }
}
