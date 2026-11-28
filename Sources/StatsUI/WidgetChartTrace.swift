import AppKit

/// Shared geometry for a usage trace and each half of an activity chart.
@MainActor enum WidgetChartTrace {
    static func draw<T>(_ samples: [T], value: (T) -> Double?, in rect: NSRect, downward: Bool = false,
                        color: NSColor, scale: ChartWidgetOptions.Scale, floor: Double, gradient: Bool) {
        guard rect.width > 0, rect.height > 0 else { return }
        let peak = samples.reduce(0.0) { max($0, value($1) ?? 0) }
        let base = downward ? rect.maxY : rect.minY
        let height = downward ? -rect.height : rect.height
        let step = rect.width / CGFloat(max(1, samples.count - 1))
        let trace = NSBezierPath(), area = NSBezierPath(), dots = NSBezierPath()
        var first: NSPoint?, last: NSPoint?
        func finish() {
            if let first, let last {
                if first == last {
                    dots.appendOval(in: NSRect(x: first.x - 0.65, y: first.y - 0.65, width: 1.3, height: 1.3))
                } else {
                    area.line(to: NSPoint(x: last.x, y: base))
                    area.close()
                }
            }
            first = nil; last = nil
        }
        for (index, sample) in samples.enumerated() {
            guard let number = value(sample) else { finish(); continue }
            let point = NSPoint(x: rect.maxX - CGFloat(samples.count - index - 1) * step,
                                y: base + scale.fraction(number, peak: peak, floor: floor) * height)
            if first == nil {
                first = point
                trace.move(to: point)
                area.move(to: NSPoint(x: point.x, y: base))
            } else {
                trace.line(to: point)
            }
            area.line(to: point)
            last = point
        }
        finish()
        color.set()
        if gradient, !area.isEmpty, area.bounds.height > 0,
           let ink = NSGradient(starting: color.withAlphaComponent(0.5), ending: color) {
            ink.draw(in: area, angle: downward ? 270 : 90)
        } else {
            area.fill()
        }
        trace.lineWidth = 1
        trace.stroke()
        dots.fill()
    }

    static func background(in rect: NSRect, fill: NSColor, frame: Bool) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
        fill.setFill()
        path.fill()
        if frame {
            NSColor.labelColor.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }
}

extension Array {
    mutating func resizeChart(to count: Int, padding: Element) {
        if self.count > count { removeFirst(self.count - count) }
        else if self.count < count { insert(contentsOf: repeatElement(padding, count: count - self.count), at: 0) }
    }
}
