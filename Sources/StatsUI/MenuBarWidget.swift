import AppKit

/// Embed in an NSStatusBarButton, size the item using intrinsicContentSize, and leave clicks to the button.
@MainActor public final class MenuBarWidget: NSView {
    public let module: WidgetModule
    public private(set) var style: MenuBarStyle
    public private(set) var color: WidgetColor = .automatic

    private var measurement: WidgetMeasurement?
    private var face: WidgetFace = .mini("—")
    private var foreground = NSColor.labelColor
    private var width: CGFloat = 0
    private lazy var chart = HistoryChartView()
    private lazy var icon: NSImageView = {
        let image = NSImage(systemSymbolName: module.symbol, accessibilityDescription: nil)
        let alternate: String? = switch module {
        case .cpu: "cpu"
        case .sensors: "thermometer.sun"
        case .ram, .network: nil
        }
        let view = NSImageView()
        view.image = image ?? alternate.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        view.symbolConfiguration = .init(pointSize: 14, weight: .regular)
        view.imageScaling = .scaleNone
        view.setAccessibilityElement(false)
        return view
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

    /// Applies immediately without sampling or resetting chart history.
    @discardableResult public func setColor(_ color: WidgetColor) -> Bool {
        guard color != self.color, WidgetColor.options(for: module).contains(color) else { return false }
        self.color = color
        _ = present()
        return true
    }

    /// A failed read is nil (not zero). Returns true only if the visible widget changed.
    @discardableResult public func update(_ sample: WidgetMeasurement?) -> Bool {
        guard sample == nil || sample?.module == module else { return false }
        if style != .lineChart, sample == measurement { return false }
        measurement = sample
        if (style == .icon || style == .label), color != .utilization && color != .pressure { return false }
        let plotChanged = style == .lineChart && chart.append(usage)
        if plotChanged { setAccessibilityValue(spokenValue) }
        return present() || plotChanged
    }

    private func applyStyle() {
        if face == .line { chart.removeFromSuperview() }
        if face == .icon { icon.removeFromSuperview() }
        if style == .lineChart {
            chart.reset()
            chart.append(usage)
            addSubview(chart)
        } else if style == .icon {
            addSubview(icon)
        }
        _ = present(force: true)
    }

    private var usage: Double? {
        switch measurement {
        case .cpu(let value), .ram(let value, _): (0...1).contains(value) ? value : nil
        default: nil
        }
    }

    private func presentation(tint: NSColor) -> WidgetFace {
        switch style {
        case .mini:
            if case .sensors(let selected, _) = measurement { return .mini(selected ?? "—") }
            return .mini(usage.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
        case .speed:
            guard case .network(let up, let down) = measurement else { return .speed("—", .labelColor, "—", .labelColor) }
            func arrowColor(_ value: Double, _ automatic: NSColor) -> NSColor {
                guard value.isFinite && value >= 1024 else { return .labelColor }
                return color == .automatic ? automatic : tint
            }
            return .speed(Self.speed(up), arrowColor(up, .systemRed), Self.speed(down), arrowColor(down, .systemBlue))
        case .stack:
            guard case .sensors(_, let values) = measurement, !values.isEmpty else { return .stack(["—"]) }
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

    private func present(force: Bool = false) -> Bool {
        var pressure: WidgetPressure?
        if case .ram(_, let level) = measurement { pressure = level }
        let tint = color.foreground(for: style, usage: usage, pressure: pressure)
        let next = presentation(tint: tint)
        let faceChanged = next != face
        guard force || faceChanged || tint != foreground else { return false }
        face = next
        foreground = tint
        if force || faceChanged {
            let nextWidth = face.width(module: module, iconWidth: iconWidth)
            if nextWidth != width {
                width = nextWidth
                invalidateIntrinsicContentSize()
            }
        }
        setAccessibilityValue(spokenValue)
        switch face {
        case .line:
            chart.boxColor = color == .utilization ? .textBackgroundColor : .labelColor
            chart.strokeColor = tint
        case .icon: icon.contentTintColor = tint
        default: break
        }
        if force { needsLayout = true }
        needsDisplay = true
        return true
    }

    private var iconWidth: CGFloat {
        guard style == .icon else { return 0 }
        return ceil(icon.intrinsicContentSize.width > 0 ? icon.intrinsicContentSize.width : 16)
    }

    public var displayText: String {
        switch face {
        case .mini(let value): value
        case .speed(let up, _, let down, _): "Upload \(up), download \(down)"
        case .stack(let values): values.joined(separator: ", ")
        case .line: chart.displayText
        case .label, .icon: module.rawValue
        }
    }

    public var spokenValue: String {
        let text = displayText
        let spoken = text == "—" ? "Unavailable" : text
        guard color == .pressure, case let .ram(_, pressure?) = measurement else { return spoken }
        let level: String = switch pressure {
        case .normal: "normal"
        case .warning: "warning"
        case .critical: "critical"
        }
        return "\(spoken), memory pressure \(level)"
    }

    public override var intrinsicContentSize: NSSize { NSSize(width: width, height: 22) }

    public override func layout() {
        super.layout()
        if face == .line { chart.frame = bounds.insetBy(dx: WidgetFace.inset, dy: 0) }
        if face == .icon { icon.frame = bounds }
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        face.draw(module: module, in: bounds, tint: foreground)
    }
}
