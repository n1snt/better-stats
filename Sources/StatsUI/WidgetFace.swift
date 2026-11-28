import AppKit

/// The visible strings and direction colors, not the raw sample.
enum WidgetFace: Equatable {
    case mini(String), speed(String, NSColor, String, NSColor), stack([String]), line, label, icon

    static let inset: CGFloat = 3

    @MainActor func width(module: WidgetModule, iconWidth: CGFloat) -> CGFloat {
        let content: CGFloat
        switch self {
        case .mini(let value): content = max(31, Self.miniWidth(value, module))
        case .speed(let up, _, let down, _):
            content = 8 + max(48, Self.width(up, 9, .light), Self.width(down, 9, .light))
        case .stack(let values):
            content = max(16, Self.stackColumns(values) { _, _, _ in })
        case .line: content = 32
        case .label:
            content = Self.letters(module).map { Self.width(String($0), 7) }.max() ?? 0
        case .icon: content = iconWidth
        }
        return content + Self.inset * 2
    }

    @MainActor func draw(module: WidgetModule, in bounds: NSRect, tint: NSColor) {
        let y = bounds.midY
        switch self {
        case .mini(let value):
            let x = bounds.midX - Self.miniWidth(value, module) / 2
            Self.text(Self.miniLabel(module), 7, .light, .labelColor, at: x, y + 6)
            Self.text(value, 12, .regular, tint, at: x, y - 4)
        case .speed(let up, let sending, let down, let receiving):
            for (value, cy, color, sign) in [(up, y + 5, sending, CGFloat(1)), (down, y - 5, receiving, -1)] {
                let x = Self.inset + 3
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
                Self.text(value, 9, .light, tint, at: bounds.maxX - Self.inset, cy, alignment: .right)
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
        case .label:
            let letters = Self.letters(module)
            for (i, letter) in letters.enumerated() {
                let offset = CGFloat(letters.count - 1) / 2 - CGFloat(i)
                Self.text(String(letter), 7, .regular, tint, at: bounds.midX, y + offset * 7, alignment: .center)
            }
        case .line, .icon: break // Child views draw themselves.
        }
    }

    private static func miniLabel(_ module: WidgetModule) -> String {
        module == .sensors ? "Sensor" : module.rawValue
    }

    private static func letters(_ module: WidgetModule) -> Substring {
        module.rawValue.uppercased().prefix(3)
    }

    @MainActor private static func miniWidth(_ value: String, _ module: WidgetModule) -> CGFloat {
        max(width(miniLabel(module), 7, .light), width(value, 12))
    }

    @MainActor private static func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width)
    }

    @MainActor private static func text(_ value: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor,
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
