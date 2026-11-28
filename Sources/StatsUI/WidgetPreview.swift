import SwiftUI

/// Draw the actual status item at its intrinsic size. No timers, readers or raster thumbnails.
public struct WidgetPreview: NSViewRepresentable {
    public let module: WidgetModule
    public let style: MenuBarStyle
    public let color: WidgetColor

    public init(module: WidgetModule, style: MenuBarStyle, color: WidgetColor) {
        self.module = module
        self.style = style
        self.color = color
    }

    public func makeNSView(context: Context) -> MenuBarWidget {
        let widget = MenuBarWidget(module: module, style: style)
        if style == .lineChart || style == .networkChart {
            // Deterministic preview trace, never inserted into measured history.
            for i in 0..<60 {
                let value = 0.5 + 0.32 * sin(Double(i) * 0.28) + 0.14 * cos(Double(i) * 1.74)
                widget.update(.moduleValue(module: module, text: nil, lines: [], fraction: value,
                                           readRate: (1 - value) * 2e6, writeRate: value * 1e6))
            }
        } else {
            widget.update(example)
        }
        widget.setColor(color)
        return widget
    }

    public func updateNSView(_ widget: MenuBarWidget, context: Context) {
        widget.reloadAppearance()
        widget.setColor(color)
    }

    // Module preview values from Stats Modules/*/config.plist and Kit/Widgets.
    private var example: WidgetMeasurement {
        switch module {
        case .cpu: return .cpu(usage: 0.12, system: 0.04, user: 0.08, cores: [0.36, 0.28, 0.32, 0.26],
                               clusters: [.init(.efficiency, 0.32), .init(.performance, 0.29)])
        case .ram:
            let fields = RAMWidgetText(sizes: [.total: 17_179_869_184, .used: 8_858_370_048, .free: 8_321_499_136],
                                       swapins: 11, swapouts: 4, pressure: .normal, percentage: 29)
            return .ram(usage: 0.58, pressure: .normal, free: "7.75 GB", used: "8.25 GB", segments: [0.36, 0.12, 0.10], textFields: fields)
        case .network: return .network(uploadBytesPerSecond: 130_000, downloadBytesPerSecond: 2_500_000, text: "192.168.0.1", connected: true)
        case .sensors: return .sensors(selected: "38°", stack: ["38°", "41°"], fanFractions: [0.36, 0.30])
        case .gpu: return .moduleValue(module: module, text: "32%", lines: [], fraction: 0.32, readRate: nil, writeRate: nil)
        case .disk: return .moduleValue(module: module, text: "47.85 GB", lines: ["47.85 GB", "184.84 GB"],
                                        fraction: 0.36, readRate: 5e6, writeRate: 1e6)
        case .battery: return .moduleValue(module: module, text: "72%", lines: ["72%", "6:55"], fraction: 0.72, readRate: nil, writeRate: nil)
        case .bluetooth: return .moduleValue(module: module, text: "98%", lines: ["98%"], fraction: nil, readRate: nil, writeRate: nil)
        case .clock: return .moduleValue(module: module, text: "13:45", lines: ["23.03.2023 13:45"], fraction: nil, readRate: nil, writeRate: nil)
        }
    }
}
