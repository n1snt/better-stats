import AppKit

/// Embed in an NSStatusBarButton, size the item using intrinsicContentSize, and leave clicks to the button.
@MainActor public final class MenuBarWidget: NSView {
    public let module: WidgetModule
    public private(set) var style: MenuBarStyle

    private enum Display: Equatable {
        case mini(String), speed(String, Bool, String, Bool), stack([String]), line, label, icon
    }

    private var measurement: WidgetMeasurement?
    private var display: Display = .mini("—")
    private lazy var chart = HistoryChartView()
    private lazy var symbol: NSImage? = {
        let image = NSImage(systemSymbolName: module.symbol, accessibilityDescription: nil)
        // Stats specifies alternate symbols for older macOS releases on these two modules.
        let alternate: String? = switch module {
        case .cpu: "cpu"
        case .sensors: "thermometer.sun"
        case .ram, .network: nil
        }
        let resolved = image ?? alternate.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        return resolved?.withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
    }()

    public init(module: WidgetModule, style: MenuBarStyle? = nil) {
        self.module = module
        self.style = style.flatMap { module.styles.contains($0) ? $0 : nil } ?? module.defaultStyle
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(module.rawValue)
        applyStyle()
        setFrameSize(intrinsicContentSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Returns false for unsupported or unchanged choices. Reuses the most recent sample.
    @discardableResult public func setStyle(_ style: MenuBarStyle) -> Bool {
        guard style != self.style, module.styles.contains(style) else { return false }
        self.style = style
        applyStyle()
        return true
    }

    /// A failed read is nil (not zero). Returns true only if the visible widget changed.
    @discardableResult public func update(_ sample: WidgetMeasurement?) -> Bool {
        guard sample == nil || sample?.module == module else { return false }
        if style != .lineChart, sample == measurement { return false }
        measurement = sample
        if style == .lineChart {
            guard chart.append(usage) else { return false }
            setAccessibilityValue(chart.displayText)
            return true
        }
        let next = presentation()
        guard next != display else { return false }
        apply(next)
        return true
    }

    private func applyStyle() {
        if style == .lineChart {
            chart.frame = bounds
            chart.autoresizingMask = [.width, .height]
            addSubview(chart)
            chart.reset()
            if let usage { chart.append(usage) }
        } else if display == .line {
            chart.removeFromSuperview()
        }
        apply(presentation())
    }

    private var usage: Double? {
        switch measurement {
        case .cpu(let value), .ram(let value): (0...1).contains(value) ? value : nil
        default: nil
        }
    }

    private func presentation() -> Display {
        switch style {
        case .mini:
            if case .sensors(let selected, _) = measurement { return .mini(selected ?? "—") }
            return .mini(usage.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
        case .speed:
            guard case .network(let up, let down) = measurement else { return .speed("—", false, "—", false) }
            return .speed(Self.speed(up), up.isFinite && up >= 1024,
                          Self.speed(down), down.isFinite && down >= 1024)
        case .stack:
            guard case .sensors(_, let values) = measurement else { return .stack(["—"]) }
            return .stack(values)
        case .lineChart: return .line
        case .label: return .label
        case .icon: return .icon
        }
    }

    private static func speed(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes >= 0 else { return "—" }
        switch bytes {
        case ..<1e3: return "0 KB/s"
        case ..<1e6: return String(format: "%.0f KB/s", bytes / 1e3)
        case ..<1e8: return String(format: "%.1f MB/s", bytes / 1e6)
        case ..<1e9: return String(format: "%.0f MB/s", bytes / 1e6)
        case ..<1e12: return String(format: "%.1f GB/s", bytes / 1e9)
        default: return String(format: "%.1f TB/s", bytes / 1e12)
        }
    }

    private func apply(_ next: Display) {
        display = next
        setAccessibilityValue(displayText)
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    public var displayText: String {
        switch display {
        case .mini(let value): value
        case .speed(let up, _, let down, _): "Upload \(up), download \(down)"
        case .stack(let values): values.joined(separator: ", ")
        case .line: chart.displayText
        case .label, .icon: module.rawValue
        }
    }

    public override var intrinsicContentSize: NSSize {
        let width: CGFloat
        switch display {
        case .mini(let value): width = max(31, Self.width(value, at: 12) + 2)
        case .speed: width = 55
        case .stack(let values): width = stackColumns(values, draw: false)
        case .line: width = 32
        case .label: width = 8
        case .icon: width = ceil(symbol?.size.width ?? 16) + 2
        }
        return NSSize(width: width, height: 22)
    }

    private static func width(_ text: String, at size: CGFloat) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size)]).width)
    }

    private func text(_ value: String, _ size: CGFloat, _ weight: NSFont.Weight,
                      x: CGFloat, centerY: CGFloat, rightAligned: Bool = false) {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                       .foregroundColor: NSColor.labelColor]
        let string = value as NSString
        let size = string.size(withAttributes: attrs)
        string.draw(at: CGPoint(x: rightAligned ? x - size.width : x, y: centerY - size.height / 2), withAttributes: attrs)
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let y = bounds.midY
        switch display {
        case .mini(let value):
            text(module == .sensors ? "Sensor" : module.rawValue, 7, .light, x: 1, centerY: y + 5.5)
            text(value, 12, .regular, x: 1, centerY: y - 3.5)
        case .speed(let up, let sending, let down, let receiving):
            for (value, cy, color) in [(up, y + 4.5, sending ? NSColor.systemRed : .labelColor),
                                       (down, y - 4.5, receiving ? NSColor.systemBlue : .labelColor)] {
                color.setFill()
                NSBezierPath(ovalIn: NSRect(x: 0, y: cy - 3, width: 6, height: 6)).fill()
                text(value, 9, .light, x: bounds.maxX - 1, centerY: cy, rightAligned: true)
            }
        case .stack(let values):
            _ = stackColumns(values, draw: true)
        case .icon:
            if let symbol {
                symbol.draw(at: NSPoint(x: (bounds.width - symbol.size.width) / 2, y: y - symbol.size.height / 2),
                            from: .zero, operation: .sourceOver, fraction: 1)
            }
        case .label:
            for (i, letter) in module.rawValue.uppercased().prefix(3).enumerated() {
                text(String(letter), 7, .regular, x: 1, centerY: y + CGFloat(1 - i) * 6)
            }
        case .line: break // chart subview
        }
    }

    private func stackColumns(_ values: [String], draw: Bool) -> CGFloat {
        guard !values.isEmpty else { return 0 }
        var x: CGFloat = 2
        for i in stride(from: 0, to: values.count, by: 2) {
            if i + 1 < values.count {
                if draw {
                    text(values[i], 10, .light, x: x, centerY: bounds.midY + 5)
                    text(values[i+1], 10, .light, x: x, centerY: bounds.midY - 5)
                }
                x += max(20, Self.width(values[i], at: 10), Self.width(values[i+1], at: 10)) + 2
            } else {
                if draw { text(values[i], 13, .regular, x: x, centerY: bounds.midY) }
                x += Self.width(values[i], at: 13) + 2
            }
        }
        return x
    }
}
