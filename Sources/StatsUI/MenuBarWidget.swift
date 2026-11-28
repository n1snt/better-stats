import AppKit

/// Embed in an NSStatusBarButton, size the item using intrinsicContentSize, and leave clicks to the button.
@MainActor public final class MenuBarWidget: NSView {
    public let module: WidgetModule
    public private(set) var style: MenuBarStyle
    public private(set) var color: WidgetColor = .automatic
    private var moduleColor: WidgetColor = .automatic
    private var styleColor: WidgetColor?

    private var measurement: WidgetMeasurement?
    private let defaults: UserDefaults
    private var options: Set<WidgetOption> = []
    private var palette = WidgetChartPalette()
    private var ramFormat: RAMWidgetText.Format?
    private var speedOptions: SpeedWidgetOptions?
    private var batteryOptions: BatteryWidgetOptions?
    private var activity: WidgetActivityHistory?
    private var chartOptions: ChartWidgetOptions?
    private var face: WidgetFace = .mini("—")
    private var foreground = NSColor.labelColor
    private var width: CGFloat = 0
    private lazy var chart = HistoryChartView()
    private lazy var icon: WidgetIconView = {
        let image = NSImage(systemSymbolName: module.symbol, accessibilityDescription: nil)
        let alternate: String? = switch module {
        case .cpu: "cpu"
        case .sensors: "thermometer.sun"
        case .bluetooth: "scale.3d"
        case .battery: "battery.100percent"
        default: nil
        }
        let view = WidgetIconView()
        view.image = image ?? alternate.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        view.symbolConfiguration = .init(pointSize: 14, weight: .regular)
        view.imageScaling = .scaleNone
        view.setAccessibilityElement(false)
        return view
    }()

    public init(module: WidgetModule, style: MenuBarStyle? = nil, defaults: UserDefaults = .standard) {
        self.module = module
        self.defaults = defaults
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
        guard moduleColor != color, WidgetColor.options(for: module).contains(color) else { return false }
        moduleColor = color
        guard styleColor == nil else { return false }
        self.color = moduleColor
        _ = present(force: true)
        return true
    }

    @discardableResult public func reloadAppearance() -> Bool {
        guard readAppearance() else { return false }
        return present(force: true)
    }

    @discardableResult private func readAppearance() -> Bool {
        let next = WidgetOption.enabled(for: module, style: style, in: defaults)
        let override = WidgetColor.override(for: module, style: style, in: defaults)
        let chartPalette = WidgetChartPalette(module: module, style: style, defaults: defaults)
        let trace = ChartWidgetOptions(module: module, style: style, defaults: defaults)
        let speed = style == .speed ? SpeedWidgetOptions(module, in: defaults) : nil
        let battery = BatteryWidgetOptions(style, in: defaults)
        let format = module == .ram && style == .text
            ? RAMWidgetText.Format(defaults.string(forKey: RAMWidgetText.key) ?? RAMWidgetText.defaultFormat) : nil
        guard next != options || override != styleColor || chartPalette != palette || format != ramFormat ||
                trace != chartOptions || speed != speedOptions || battery != batteryOptions else { return false }
        batteryOptions = battery
        speedOptions = speed
        chartOptions = trace
        if let trace {
            if style == .lineChart { chart.resize(to: trace.count) }
            else { activity?.resize(to: trace.count) }
        }
        options = next
        palette = chartPalette
        ramFormat = format
        styleColor = override
        color = override ?? moduleColor
        return true
    }

    /// A failed read is nil (not zero). Returns true only if the visible widget changed.
    @discardableResult public func update(_ sample: WidgetMeasurement?) -> Bool {
        guard sample == nil || sample?.module == module else { return false }
        if style != .lineChart && style != .networkChart, sample == measurement { return false }
        measurement = sample
        if style == .icon, module == .sensors { updateFan() }
        if (style == .icon || style == .label), color != .utilization && color != .pressure { return false }
        let plotChanged: Bool = switch style {
        case .lineChart: chart.append(sample?.usage)
        case .networkChart: activity?.append(sample?.rates ?? WidgetRates()) ?? false
        default: false
        }
        if plotChanged {
            setAccessibilityValue(spokenValue)
            if style == .networkChart { needsDisplay = true }
        }
        return present() || plotChanged
    }

    private func applyStyle() {
        readAppearance()
        activity = nil
        if face == .line { chart.removeFromSuperview() }
        if face == .icon { icon.removeFromSuperview() }
        if style == .lineChart {
            chart.reset()
            chart.append(measurement?.usage)
            addSubview(chart)
        } else if style == .networkChart {
            activity = WidgetActivityHistory(capacity: chartOptions?.count ?? 60)
            _ = activity?.append(measurement?.rates ?? WidgetRates())
        } else if style == .icon {
            addSubview(icon)
        }
        _ = present(force: true)
    }

    private func present(force: Bool = false) -> Bool {
        let tint = color.foreground(for: style, usage: measurement?.usage, pressure: measurement?.pressure,
                                    boxed: options.contains(.box) && !options.contains(.frame), module: module)
        let next = style.face(for: module, sample: measurement, options: options, tint: tint, automatic: color == .automatic,
                              ramFormat: ramFormat, speedOptions: speedOptions, batteryOptions: batteryOptions)
        let faceChanged = next != face
        guard force || faceChanged || tint != foreground else { return false }
        face = next
        foreground = tint
        if force || faceChanged {
            let nextWidth = face.width(module: module, iconWidth: iconWidth, options: options, chartCount: chartOptions?.count ?? 60)
            if nextWidth != width {
                width = nextWidth
                invalidateIntrinsicContentSize()
            }
        }
        setAccessibilityValue(spokenValue)
        switch face {
        case .line:
            chart.boxColor = !options.contains(.box) || options.contains(.frame) ? .clear : color == .utilization ? .textBackgroundColor : .labelColor
            chart.strokeColor = tint
            chart.scale = chartOptions?.scale ?? .none
            chart.options = options
            chart.valueColor = options.contains(.valueColor)
                ? color.foreground(for: style, usage: measurement?.usage, pressure: measurement?.pressure, boxed: false, module: module) : .labelColor
            chart.needsDisplay = true
        case .icon:
            icon.contentTintColor = tint
            if module == .sensors { updateFan() }
        default: break
        }
        if force { needsLayout = true }
        needsDisplay = true
        return true
    }

    private func updateFan() {
        if options.contains(.animation), case let .sensors(_, _, fans) = measurement {
            icon.setFanRunning(fans.contains { $0.map { (0...1).contains($0) && $0 > 0 } == true })
        } else {
            icon.setFanRunning(false)
        }
    }

    private var iconWidth: CGFloat {
        guard style == .icon else { return 0 }
        return ceil(icon.intrinsicContentSize.width > 0 ? icon.intrinsicContentSize.width : 16)
    }

    public var displayText: String {
        switch face {
        case .mini(let value), .text(let value): return value
        case .speed(let speed): return speed.description
        case .battery(let battery): return battery.description
        case .activity:
            let (up, down) = measurement?.rateText ?? ("—", "—")
            return module == .disk ? "Write \(up), read \(down)" : "Upload \(up), download \(down)"
        case .memory(let free, let used): return "Free \(free), used \(used)"
        case .gauge(let gauge): return gauge.value
        case .stack(let values): return values.joined(separator: ", ")
        case .line: return chart.displayText
        case .label, .icon: return module.rawValue
        }
    }

    public var spokenValue: String {
        let text: String
        if case let .gauge(gauge) = face { text = gauge.spoken(for: module) }
        else if case let .battery(battery) = face { text = battery.spoken }
        else { text = displayText }
        let spoken = text.replacingOccurrences(of: "—", with: "Unavailable")
        guard color == .pressure, let pressure = measurement?.pressure else { return spoken }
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
        if face == .line { chart.frame = chartBounds }
        if face == .icon { icon.frame = bounds }
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if let chartOptions {
            if options.contains(.label) { WidgetFace.drawLabel(module, x: WidgetFace.inset + 3, y: bounds.midY, tint: .labelColor) }
            activity?.draw(in: chartBounds, tint: foreground, automatic: color == .automatic, options: options, chart: chartOptions)
        } else {
            face.draw(module: module, in: bounds, tint: foreground, automatic: color == .automatic, options: options, palette: palette)
        }
    }

    private var chartBounds: NSRect {
        var rect = bounds.insetBy(dx: WidgetFace.inset, dy: 0)
        if options.contains(.label) { rect.origin.x += 9; rect.size.width -= 9 }
        return rect
    }
}
