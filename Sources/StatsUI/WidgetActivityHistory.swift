import AppKit

/// Each direction has its own scale and retains its color when the chart is reversed.
struct WidgetActivityHistory {
    private var points: [WidgetRates]

    init(capacity: Int) { points = Array(repeating: WidgetRates(), count: capacity) }

    mutating func resize(to count: Int) { points.resizeChart(to: count, padding: WidgetRates()) }

    mutating func append(_ rates: WidgetRates) -> Bool {
        guard !points.allSatisfy({ $0 == rates }) else { return false }
        points.removeFirst()
        points.append(rates)
        return true
    }

    @MainActor func draw(in bounds: NSRect, tint: NSColor, automatic: Bool,
                         options: Set<WidgetOption>, chart: ChartWidgetOptions) {
        let box = bounds.insetBy(dx: 0.5, dy: 2)
        guard box.width > 2, box.height > 2 else { return }
        let boxed = options.contains(.box) && !options.contains(.frame)
        WidgetChartTrace.background(in: box, fill: boxed ? .labelColor : .clear, frame: options.contains(.frame))
        let plot = box.insetBy(dx: 1, dy: 1)
        for output in [true, false] {
            let downward = output == options.contains(.reverseOrder)
            let half = NSRect(x: plot.minX, y: downward ? plot.minY : plot.midY, width: plot.width, height: plot.height / 2)
            let ink = output ? chart.uploadColor : chart.downloadColor
            let color = ink == .automatic ? (automatic ? (output ? .systemRed : .systemBlue) : tint)
                : ink.foreground(for: .networkChart, usage: nil, pressure: nil, boxed: boxed)
            WidgetChartTrace.draw(points, value: output ? \.output : \.input, in: half, downward: downward,
                                  color: color, scale: chart.scale, floor: 256, gradient: options.contains(.gradientFill))
        }
    }
}
