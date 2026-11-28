import AppKit

/// The visible strings and direction colors, not the raw sample.
enum WidgetFace: Equatable {
    case mini(String), speed(String, NSColor, String, NSColor), stack([String]), line, label, icon
    case text(String), memory(String, String), gauge(WidgetGauge), activity

    static let inset: CGFloat = 3

    @MainActor func width(module: WidgetModule, iconWidth: CGFloat, options: Set<WidgetOption>, chartCount: Int) -> CGFloat {
        let content: CGFloat
        switch self {
        case .mini(let value): content = options.contains(.label) ? max(31, Self.miniWidth(value, module)) : Self.width(value, 13)
        case .speed(let up, _, let down, _):
            content = 8 + max(options.contains(.units) ? 48 : 30,
                              Self.width(Self.speedValue(up, options), 9, .light),
                              Self.width(Self.speedValue(down, options), 9, .light))
        case .stack(let values):
            content = max(16, Self.stackColumns(values) { _, _, _ in })
        case .line, .activity:
            let line: CGFloat = switch chartCount { case 30: 24; case 90: 42; case 120: 52; default: 32 }
            content = line - (self == .activity ? 2 : 0) + (options.contains(.label) ? 9 : 0)
        case .text(let value): content = Self.width(value, 12)
        case .memory(let free, let used):
            content = (options.contains(.symbols) ? 13 : 0) + max(40, Self.width(free, 9, .light), Self.width(used, 9, .light))
        case .gauge(let gauge): content = gauge.width + (options.contains(.label) ? 9 : 0)
        case .label:
            content = max(6, Self.letters(module).map { Self.width(String($0), 7) }.max() ?? 0)
        case .icon: content = iconWidth
        }
        return content + Self.inset * 2
    }

    @MainActor func draw(module: WidgetModule, in bounds: NSRect, tint: NSColor, automatic: Bool, options: Set<WidgetOption>,
                         palette: WidgetChartPalette) {
        let y = bounds.midY
        switch self {
        case .mini(let value):
            guard options.contains(.label) else {
                Self.text(value, 13, .regular, tint, at: bounds.midX, y, alignment: .center)
                return
            }
            let x = bounds.midX - Self.miniWidth(value, module) / 2
            Self.text(Self.miniLabel(module), 7, .light, .labelColor, at: x, y + 6)
            Self.text(value, 12, .regular, tint, at: x, y - 4)
        case .speed(let up, let sending, let down, let receiving):
            let offset: CGFloat = options.contains(.reverseOrder) ? -5 : 5
            for (value, cy, color, sign) in [(up, y + offset, sending, CGFloat(1)), (down, y - offset, receiving, -1)] {
                let x = Self.inset + 3
                if module == .disk { Self.text(sign == 1 ? "W" : "R", 9, .regular, color, at: x, cy, alignment: .center) }
                else {
                    let tip = NSPoint(x: x, y: cy + sign * 3.5)
                    let arrow = NSBezierPath()
                    arrow.move(to: NSPoint(x: x, y: cy - sign * 3.5))
                    arrow.line(to: tip)
                    arrow.move(to: NSPoint(x: x - 2.5, y: cy + sign))
                    arrow.line(to: tip)
                    arrow.line(to: NSPoint(x: x + 2.5, y: cy + sign))
                    arrow.lineCapStyle = .round
                    arrow.lineJoinStyle = .round
                    color.setStroke()
                    arrow.stroke()
                }
                Self.text(Self.speedValue(value, options), 9, .light, tint, at: bounds.maxX - Self.inset, cy, alignment: .right)
            }
        case .stack(let values):
            if values.count == 1 {
                Self.text(values[0], 13, .regular, tint, at: bounds.midX, y, alignment: .center)
                return
            }
            _ = Self.stackColumns(values) { x, top, bottom in
                if let bottom {
                    Self.text(top, 10, .light, tint, at: x + Self.inset, y + 5)
                    Self.text(bottom, 10, .light, tint, at: x + Self.inset, y - 5)
                } else {
                    Self.text(top, 13, .regular, tint, at: x + Self.inset, y)
                }
            }
        case .text(let value): Self.text(value, 12, .regular, tint, at: bounds.midX, y, alignment: .center)
        case .memory(let free, let used):
            let offset: CGFloat = options.contains(.reverseOrder) ? -5 : 5
            for (value, cy, symbol) in [(free, y + offset, "F:"), (used, y - offset, "U:")] {
                if options.contains(.symbols) { Self.text(symbol, 9, .light, tint, at: Self.inset, cy) }
                Self.text(value, 9, .light, tint, at: bounds.maxX - Self.inset, cy, alignment: .right)
            }
        case .gauge(let gauge):
            var plot = bounds.insetBy(dx: Self.inset, dy: 0)
            if options.contains(.label) {
                Self.drawLabel(module, x: plot.minX + 3, y: y, tint: .labelColor)
                plot.origin.x += 9
                plot.size.width -= 9
            }
            gauge.draw(in: plot, tint: tint, automatic: automatic, box: options.contains(.box), palette: palette)
        case .label: Self.drawLabel(module, x: bounds.midX, y: y, tint: tint)
        case .line, .icon, .activity: break
        }
    }

    @MainActor static func drawLabel(_ module: WidgetModule, x: CGFloat, y: CGFloat, tint: NSColor) {
        let letters = letters(module)
        for (i, letter) in letters.enumerated() {
            let offset = CGFloat(letters.count - 1) / 2 - CGFloat(i)
            text(String(letter), 7, .regular, tint, at: x, y + offset * 7, alignment: .center)
        }
    }

    private static func speedValue(_ text: String, _ options: Set<WidgetOption>) -> String {
        guard !options.contains(.units), let space = text.lastIndex(where: \.isWhitespace) else { return text }
        return String(text[..<space])
    }

    private static func miniLabel(_ module: WidgetModule) -> String {
        switch module {
        case .sensors: "Sensor"
        case .disk: "SSD"
        case .battery: "BAT"
        default: module.rawValue
        }
    }

    private static func letters(_ module: WidgetModule) -> Substring {
        switch module {
        case .disk: "SSD"
        case .clock: "CLK"
        case .bluetooth: "BLE"
        default: module.rawValue.uppercased().prefix(3)
        }
    }

    @MainActor private static func miniWidth(_ value: String, _ module: WidgetModule) -> CGFloat {
        max(width(miniLabel(module), 7, .light), width(value, 12))
    }

    @MainActor static func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width)
    }

    @MainActor static func text(_ value: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor,
                                        at x: CGFloat, _ y: CGFloat, alignment: NSTextAlignment = .left) {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                    .foregroundColor: value == "—" ? NSColor.labelColor : color]
        let string = value as NSString
        let size = string.size(withAttributes: attrs)
        let offset = alignment == .right ? size.width : (alignment == .center ? size.width / 2 : 0)
        string.draw(at: NSPoint(x: x - offset, y: y - size.height / 2), withAttributes: attrs)
    }

    @MainActor private static func stackColumns(_ values: [String], _ visit: (CGFloat, String, String?) -> Void) -> CGFloat {
        var x: CGFloat = 0
        for i in stride(from: 0, to: values.count, by: 2) {
            let top = values[i]
            let bottom = i + 1 < values.count ? values[i + 1] : nil
            if i != 0 { x += 2 }
            visit(x, top, bottom)
            if let bottom { x += max(20, width(top, 10, .light), width(bottom, 10, .light)) }
            else { x += width(top, 13) }
        }
        return x
    }
}
