import AppKit

/// A fixed-width history of normalized samples, right aligned. Missing samples break the line.
/// The owner supplies measurements; the chart never schedules a read or a redraw timer.
@MainActor public final class HistoryChartView: NSView {
    public var capacity: Int { points.count }
    private var points: [Double?]
    var scale: ChartWidgetOptions.Scale = .none
    var options: Set<WidgetOption> = [.gradientFill, .box]
    var valueColor = NSColor.labelColor
    var strokeColor = NSColor.controlAccentColor {
        didSet { if oldValue != strokeColor { needsDisplay = true } }
    }
    var boxColor = NSColor.labelColor {
        didSet { if oldValue != boxColor { needsDisplay = true } }
    }

    public init(capacity: Int = 60) {
        points = Array(repeating: nil, count: min(1024, max(1, capacity)))
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Usage history")
        setAccessibilityValue("Unavailable")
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

    func resize(to count: Int) {
        guard count != capacity else { return }
        points.resizeChart(to: count, padding: nil)
        needsDisplay = true
    }

    private func invalidateChart() {
        setAccessibilityValue(displayText == "—" ? "Unavailable" : displayText)
        needsDisplay = true
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        var box = bounds.insetBy(dx: 0.5, dy: 2)
        if options.contains(.value) {
            WidgetFace.text(displayText, 8, .regular, valueColor, at: box.maxX - 1, bounds.maxY - 4.5, alignment: .right)
            box.size.height -= 8
        }
        guard box.width > 2, box.height > 2 else { return }
        WidgetChartTrace.background(in: box, fill: boxColor, frame: options.contains(.frame))
        WidgetChartTrace.draw(points, value: { $0 }, in: box.insetBy(dx: 1, dy: 1), color: strokeColor,
                              scale: scale, floor: 0.01, gradient: options.contains(.gradientFill))
    }
}
