import AppKit

struct BatteryWidgetFace: Equatable {
    let options: BatteryWidgetOptions
    let level: Double?
    let power: BatteryWidgetReading.Power?
    let lines: [String]
    let timeLabel: String?
    let showInnerPercentage: Bool
    let hasIcon: Bool

    init(_ sample: WidgetMeasurement?, options: BatteryWidgetOptions, icon: Bool) {
        self.options = options
        hasIcon = icon
        let reading: BatteryWidgetReading?
        if case .battery(let battery) = sample { reading = battery }
        else { reading = nil }
        let level = sample?.usage
        self.level = icon ? level : nil
        power = icon ? reading?.power : nil
        let percent = level.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
        let time = BatteryWidgetReading.time(reading?.minutes, short: options.shortTime)
        let hide = icon && options.hideWhenFull && (level == 1 || reading?.held == true)
        let info = hide && options.info != .innerPercentage ? BatteryWidgetOptions.Info.none : options.info
        showInnerPercentage = info == .innerPercentage
        switch info {
        case .none, .innerPercentage: lines = []; timeLabel = nil
        case .percentage: lines = [percent]; timeLabel = nil
        case .time: lines = [time ?? "—"]; timeLabel = time ?? "—"
        case .percentageAndTime, .timeAndPercentage:
            // Stats details collapses to the percentage if there is no time estimate.
            if !icon && time == nil { lines = [percent]; timeLabel = nil }
            else {
                lines = info == .percentageAndTime ? [percent, time ?? "—"] : [time ?? "—", percent]
                timeLabel = time ?? "—"
            }
        }
    }

    var description: String {
        guard hasIcon else { return lines.joined(separator: ", ") }
        var parts = [level.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"]
        if let timeLabel { parts.append("Time remaining \(timeLabel)") }
        switch power {
        case .battery: parts.append("On battery")
        case .charging: parts.append("Charging")
        case .pluggedIn: parts.append("Plugged in, not charging")
        case .adapterUnknown: parts.append("Plugged in, charging state unavailable")
        case .unknown: parts.append("Power source unavailable")
        case nil: break
        }
        return parts.joined(separator: ", ")
    }

    var spoken: String {
        guard !hasIcon, let timeLabel else { return description }
        var values = lines
        values[options.info == .percentageAndTime ? 1 : 0] = "Time remaining \(timeLabel)"
        return values.joined(separator: ", ")
    }

    private var charger: Bool { power == .charging || power == .pluggedIn || power == .adapterUnknown }
    private var externalCharger: Bool { charger && (!options.chargerInside || level == nil) }
    private var iconWidth: CGFloat { options.xl ? 30 : 26 }
    private var textSize: CGFloat { lines.count > 1 ? 9 : 12 }
    @MainActor private var textWidth: CGFloat { lines.map { WidgetFace.width($0, textSize) }.max() ?? 0 }
    @MainActor var width: CGFloat {
        textWidth + (hasIcon ? (lines.isEmpty ? 0 : 3) + iconWidth + (externalCharger ? 12 : 0) : 0)
    }

    @MainActor func draw(in rect: NSRect, tint: NSColor, automatic: Bool) {
        let textColumn = rect.width - (hasIcon ? (lines.isEmpty ? 0 : 3) + iconWidth + (externalCharger ? 12 : 0) : 0)
        for (index, line) in lines.enumerated() {
            let y = rect.midY + (lines.count == 1 ? 0 : index == 0 ? 5 : -5)
            WidgetFace.text(line, textSize, .regular, tint, at: rect.minX + textColumn / 2, y, alignment: .center)
        }
        guard hasIcon else { return }
        let h: CGFloat = options.xl ? 14 : 12
        let body = NSRect(x: rect.maxX - iconWidth + 1, y: rect.midY - h / 2, width: iconWidth - 5, height: h)
        tint.withAlphaComponent(0.65).set()
        NSBezierPath(roundedRect: body, xRadius: 2, yRadius: 2).stroke()
        NSBezierPath(roundedRect: NSRect(x: body.maxX + 1, y: rect.midY - 2, width: 2, height: 4), xRadius: 1, yRadius: 1).fill()
        if let level {
            let ink: NSColor
            if level < 0.2, options.colorize || automatic { ink = .systemRed }
            else if options.colorize && level < 1 { ink = level <= 0.4 ? .systemOrange : .systemGreen }
            else { ink = tint }
            let inner = body.insetBy(dx: 1.5, dy: 1.5)
            let showNumber = showInnerPercentage && (!charger || externalCharger)
            if showNumber {
                ink.withAlphaComponent(0.55).setFill()
                NSBezierPath(roundedRect: inner, xRadius: 1, yRadius: 1).fill()
            }
            var fill = inner
            fill.size.width *= level
            ink.setFill()
            NSBezierPath(roundedRect: fill, xRadius: 1, yRadius: 1).fill()
            if showNumber {
                WidgetFace.text("\(Int((level * 100).rounded()))", options.xl ? 9 : 8, .bold, .textBackgroundColor,
                                at: body.midX, rect.midY, alignment: .center)
            }
        } else { WidgetFace.text("?", 10, .bold, tint, at: body.midX, rect.midY, alignment: .center) }
        if charger {
            let x = externalCharger ? body.minX - 7 : body.midX
            drawCharger(at: NSPoint(x: x, y: rect.midY), tint: tint)
        }
    }

    @MainActor private func drawCharger(at center: NSPoint, tint: NSColor) {
        guard power != .adapterUnknown else {
            tint.setFill()
            NSBezierPath(ovalIn: NSRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9)).fill()
            WidgetFace.text("?", 8, .bold, .textBackgroundColor, at: center.x, center.y, alignment: .center)
            return
        }
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: center.x + x, y: center.y + y) }
        let shape = NSBezierPath()
        if power == .charging {
            shape.move(to: p(2, 5)); shape.line(to: p(-3, -0.5)); shape.line(to: p(-0.5, -0.5))
            shape.line(to: p(-2, -5)); shape.line(to: p(3, 1)); shape.line(to: p(0.5, 1)); shape.close()
        } else {
            shape.move(to: p(-3, 1)); shape.line(to: p(-3, -1)); shape.line(to: p(-0.6, -3)); shape.line(to: p(-0.6, -5))
            shape.line(to: p(0.6, -5)); shape.line(to: p(0.6, -3)); shape.line(to: p(3, -1)); shape.line(to: p(3, 1))
            shape.line(to: p(2, 1)); shape.line(to: p(2, 4)); shape.line(to: p(1, 4)); shape.line(to: p(1, 1))
            shape.line(to: p(-1, 1)); shape.line(to: p(-1, 4)); shape.line(to: p(-2, 4)); shape.line(to: p(-2, 1)); shape.close()
        }
        NSColor.textBackgroundColor.setStroke()
        shape.lineWidth = 1.5
        shape.stroke()
        tint.setFill()
        shape.fill()
    }
}
