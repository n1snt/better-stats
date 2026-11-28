import AppKit

struct SpeedWidgetFace: Equatable {
    struct Row: Equatable {
        let input: Bool
        let label, rate, symbol: String
        let iconInk, valueInk: NSColor
    }

    let options: SpeedWidgetOptions
    let units: Bool
    let rows: [Row]

    @MainActor init(_ module: WidgetModule, sample: WidgetMeasurement?, options: SpeedWidgetOptions, units: Bool, tint: NSColor, automatic: Bool) {
        self.options = options
        self.units = units
        let rates = sample?.rates ?? WidgetRates()
        let texts = sample?.rateText ?? ("—", "—")
        func row(input: Bool) -> Row {
            let rate = input ? rates.input : rates.output
            let choice = input ? options.downloadColor : options.uploadColor
            let ink: NSColor
            if options.monochrome { ink = NSColor(white: (input ? 113 : 145) / 255, alpha: 1) }
            else if choice != .automatic { ink = choice.foreground(for: .speed, usage: nil, pressure: nil) }
            else { ink = automatic ? (input ? .systemBlue : .systemRed) : tint }
            func color(_ mode: SpeedWidgetOptions.ColorMode) -> NSColor {
                guard let rate else { return .labelColor }
                switch mode {
                case .none: return tint
                case .default: return rate < 1024 ? .labelColor : ink
                case .transparent: return rate < 1024 ? .clear : ink
                case .constant: return ink
                }
            }
            let label = module == .disk ? (input ? "Read" : "Write") : (input ? "Download" : "Upload")
            return Row(input: input, label: label, rate: input ? texts.1 : texts.0, symbol: String(label.prefix(1)),
                       iconInk: color(options.iconColor), valueInk: color(options.valueColor))
        }
        rows = switch options.directions {
        case .outputInput: [row(input: false), row(input: true)]
        case .inputOutput: [row(input: true), row(input: false)]
        case .input: [row(input: true)]
        case .output: [row(input: false)]
        }
    }

    var description: String {
        rows.enumerated().map { index, row in "\(index == 0 ? row.label : row.label.lowercased()) \(row.rate)" }.joined(separator: ", ")
    }

    private var stacked: Bool { options.mode == .twoRows }
    private var size: CGFloat { stacked ? 9 : 11 }
    private var weight: NSFont.Weight { stacked ? .light : .regular }
    private var iconWidth: CGFloat { options.icon == .none ? 0 : stacked ? 8 : 11 }
    private func text(_ row: Row) -> String {
        guard !units, let split = row.rate.lastIndex(where: \.isWhitespace) else { return row.rate }
        return String(row.rate[..<split])
    }
    @MainActor private var valueWidth: CGFloat {
        guard options.value else { return 0 }
        return max(stacked ? (units ? 48 : 30) : (units ? 58 : 32),
                   rows.map { WidgetFace.width(text($0), size, weight) }.max() ?? 0)
    }
    @MainActor var width: CGFloat {
        let cell = iconWidth + valueWidth
        return stacked || rows.count == 1 ? cell : cell * 2 + 6
    }

    @MainActor func draw(in bounds: NSRect) {
        let cell = stacked || rows.count == 1 ? bounds.width : (bounds.width - 6) / 2
        let valueWidth = max(0, cell - iconWidth)
        for (index, row) in rows.enumerated() {
            let y = bounds.midY + (stacked ? (index == 0 ? 5 : -5) : 0)
            let x = bounds.minX + (stacked ? 0 : CGFloat(index) * (iconWidth + valueWidth + 6))
            let iconX = x + (options.iconAlignment == .right ? valueWidth : 0) + iconWidth / 2
            if row.rate == "—", !options.value {
                WidgetFace.text("—", size, weight, .labelColor, at: iconX, y, alignment: .center)
            } else {
                switch options.icon {
                case .none: break
                case .dots:
                    let r: CGFloat = stacked ? 3 : 4
                    row.iconInk.setFill()
                    NSBezierPath(ovalIn: NSRect(x: iconX-r, y: y-r, width: 2*r, height: 2*r)).fill()
                case .chars, .arrows:
                    let symbol = options.icon == .chars ? row.symbol : (row.input ? "↓" : "↑")
                    WidgetFace.text(symbol, size, .regular, row.iconInk, at: iconX, y, alignment: .center)
                }
            }
            if options.value {
                let left = x + (options.iconAlignment == .left ? iconWidth : 0)
                let (offset, alignment): (CGFloat, NSTextAlignment) = switch options.valueAlignment {
                case .left: (0, .left)
                case .center: (valueWidth / 2, .center)
                case .right: (valueWidth, .right)
                }
                WidgetFace.text(text(row), size, weight, row.valueInk, at: left + offset, y, alignment: alignment)
            }
        }
    }
}
