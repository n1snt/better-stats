import AppKit

/// A fixed-width history of normalized samples, right aligned. Missing samples break the line.
/// The owner supplies measurements; the chart never schedules a read or a redraw timer.
@MainActor public final class HistoryChartView: NSView {
    public let capacity: Int
    private var points: [Double?]
    var strokeColor = NSColor.controlAccentColor {
        didSet { if oldValue != strokeColor { needsDisplay = true } }
    }
    var boxColor = NSColor.labelColor {
        didSet { if oldValue != boxColor { needsDisplay = true } }
    }

    public init(capacity: Int = 60) {
        self.capacity = min(1024, max(1, capacity))
        points = Array(repeating: nil, count: self.capacity)
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Usage history")
        setAccessibilityValue(displayText)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public var displayText: String {
        guard let value = points.last ?? nil else { return "—" }
        return "\(Int((value * 100).rounded()))%"
    }

    /// Returns false if the plotted history is unchanged (including at steady state).
    @discardableResult public func append(_ sample: Double?) -> Bool {
        let value = sample.flatMap { (0...1).contains($0) ? $0 : nil }
        guard !points.allSatisfy({ $0 == value }) else { return false }
        points.removeFirst()
        points.append(value)
        invalidateChart()
        return true
    }

    public func reset() {
        guard points.contains(where: { $0 != nil }) else { return }
        points = Array(repeating: nil, count: capacity)
        invalidateChart()
    }

    private func invalidateChart() {
        setAccessibilityValue(displayText)
        needsDisplay = true
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let box = bounds.insetBy(dx: 0, dy: 2)
        guard box.width > 2, box.height > 2 else { return }
        boxColor.setFill()
        NSBezierPath(roundedRect: box, xRadius: 2, yRadius: 2).fill()
        strokeColor.set()
        let plot = box.insetBy(dx: 1, dy: 1)
        let line = NSBezierPath()
        var connected = false
        for (index, value) in points.enumerated() {
            guard let value else { connected = false; continue }
            let x = capacity > 1 ? plot.minX + plot.width * CGFloat(index) / CGFloat(capacity - 1) : plot.maxX
            let p = NSPoint(x: x, y: plot.minY + value * plot.height)
            if connected {
                line.line(to: p)
            } else {
                NSBezierPath(ovalIn: NSRect(x: x - 0.75, y: p.y - 0.75, width: 1.5, height: 1.5)).fill()
                line.move(to: p)
            }
            connected = true
        }
        line.lineWidth = 1
        line.stroke()
    }
}
