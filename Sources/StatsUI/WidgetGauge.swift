import AppKit

enum WidgetGauge: Equatable {
    case bars([Double?]), splitBar([Double]), slices([Double], half: Bool), battery(Double, percentage: Bool), dot(String, NSColor)
    case clusters([WidgetClusterUsage])

    var value: String {
        switch self {
        case let .bars(values): values.map { $0.map(Self.percent) ?? "—" }.joined(separator: ", ")
        case let .slices(values, _), let .splitBar(values): Self.percent(values.reduce(0, +))
        case let .battery(value, _): Self.percent(value)
        case let .dot(text, _): text
        case let .clusters(groups):
            groups.map { "\($0.cluster.rawValue.capitalized) \($0.usage.map(Self.percent) ?? "—")" }.joined(separator: ", ")
        }
    }

    private static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    func spoken(for module: WidgetModule) -> String {
        let parts: [Double]
        switch self {
        case let .splitBar(values), let .slices(values, _): parts = values
        default: return value
        }
        let names = module == .cpu ? ["system", "user"] : ["app", "wired", "compressed"]
        guard names.count == parts.count else { return value }
        return ([value] + zip(names, parts).map { "\($0) \(Self.percent($1))" }).joined(separator: ", ")
    }

    @MainActor var width: CGFloat {
        switch self {
        case .bars(let values):
            switch values.count {
            case ...1: 11
            case 2: 22
            case 3...4: 30
            case 5...8: 40
            case 9...12: 50
            case 13...16: 76
            case 17...32: 84
            default: 118
            }
        case .slices: 18
        case .splitBar: 11
        case let .clusters(groups): groups.count == 1 ? 11 : groups.count == 2 ? 22 : 30
        case .battery(_, let percentage): 25 + (percentage ? WidgetFace.width(value, 12) + 3 : 0)
        case .dot: 8
        }
    }

    @MainActor func draw(in rect: NSRect, tint: NSColor, automatic: Bool, box: Bool, palette: WidgetChartPalette) {
        func ink(_ index: Int) -> NSColor {
            guard automatic else { return tint.withAlphaComponent([1.0, 0.68, 0.42][min(index, 2)]) }
            return palette.segments.indices.contains(index) ? palette.segments[index] : tint
        }
        switch self {
        case let .dot(_, ink):
            ink.setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.minX, y: rect.midY - 4, width: 8, height: 8)).fill()
        case let .battery(level, percentage):
            let body = NSRect(x: rect.maxX - 24, y: rect.midY - 5, width: 21, height: 10)
            tint.set()
            NSBezierPath(roundedRect: body, xRadius: 2, yRadius: 2).stroke()
            NSBezierPath(roundedRect: .init(x: body.maxX + 1.2, y: rect.midY - 2, width: 1.5, height: 4),
                         xRadius: 0.6, yRadius: 0.6).fill()
            var fill = body.insetBy(dx: 1.4, dy: 1.4)
            fill.size.width *= level
            NSBezierPath(roundedRect: fill, xRadius: 1, yRadius: 1).fill()
            if percentage { WidgetFace.text(value, 12, .regular, tint, at: rect.minX, rect.midY) }
        case .bars, .splitBar, .clusters:
            let plot = rect.insetBy(dx: 0, dy: 2)
            let background = NSBezierPath(roundedRect: plot, xRadius: 2, yRadius: 2)
            if box { NSColor.labelColor.setFill(); background.fill() }
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            background.addClip()
            if case let .splitBar(segments) = self {
                var y = plot.minY
                for (i, part) in segments.enumerated() {
                    let height = plot.height * part
                    ink(i).setFill()
                    NSBezierPath(rect: NSRect(x: plot.minX, y: y, width: plot.width, height: height)).fill()
                    y += height
                }
                return
            }
            let values: [Double?]
            let groups: [WidgetClusterUsage]
            switch self {
            case let .bars(bars): values = bars; groups = []
            case let .clusters(clusterBars): groups = clusterBars; values = clusterBars.map(\.usage)
            default: return
            }
            let step = plot.width / CGFloat(values.count)
            for (index, value) in values.enumerated() {
                let x = plot.minX + CGFloat(index) * step
                guard let value else {
                    WidgetFace.text("–", 7, .regular, box ? .textBackgroundColor : .labelColor, at: x + step / 2, rect.midY, alignment: .center)
                    continue
                }
                let fill = automatic && !groups.isEmpty ? palette.clusters[groups[index].cluster] ?? tint : tint
                fill.setFill()
                NSBezierPath(rect: NSRect(x: x, y: plot.minY, width: max(0.5, step - 0.5),
                                          height: plot.height * value)).fill()
            }
        case let .slices(values, half):
            let radius = rect.width / 2
            let center = NSPoint(x: rect.midX, y: half ? rect.midY - radius / 2 : rect.midY)
            let sweep: CGFloat = half ? 180 : 360
            var angle: CGFloat = half ? 180 : 90
            func sector(_ from: CGFloat, _ to: CGFloat, _ color: NSColor) {
                guard from > to else { return }
                let shape = NSBezierPath()
                shape.move(to: center)
                shape.appendArc(withCenter: center, radius: radius, startAngle: from, endAngle: to, clockwise: true)
                shape.close()
                color.setFill()
                shape.fill()
            }
            sector(angle, angle - sweep, palette.remaining)
            for (index, fraction) in values.enumerated() {
                let next = angle - sweep * fraction
                sector(angle, next, ink(index))
                angle = next
            }
        }
    }
}
