import MonitoringCore
import StatsUI
import SwiftUI

struct SpeedWidgetSettings: View {
    typealias Speed = SpeedWidgetOptions
    let module: Metric
    @AppStorage private var directions: Speed.Directions
    @AppStorage private var mode: Speed.Mode
    @AppStorage private var icon: Speed.Pictogram
    @AppStorage private var iconAlignment: Speed.Alignment
    @AppStorage private var valueAlignment: Speed.Alignment
    @AppStorage private var iconColor: Speed.ColorMode
    @AppStorage private var valueColor: Speed.ColorMode
    @AppStorage private var value: Bool
    @AppStorage private var monochrome: Bool
    @AppStorage private var uploadColor: WidgetColor
    @AppStorage private var downloadColor: WidgetColor

    init(module: Metric, widget: WidgetModule) {
        self.module = module
        func key(_ key: Speed.Key) -> String { key.key(widget) }
        let reversed = UserDefaults.standard.bool(forKey: WidgetOption.reverseOrder.key(for: widget, style: .speed))
        _directions = AppStorage(wrappedValue: reversed ? .inputOutput : .outputInput, key(.displayValue))
        _mode = AppStorage(wrappedValue: .twoRows, key(.mode))
        _icon = AppStorage(wrappedValue: module == .disk ? .chars : .dots, key(.icon))
        _iconAlignment = AppStorage(wrappedValue: .left, key(.iconAlignment))
        _valueAlignment = AppStorage(wrappedValue: .right, key(.valueAlignment))
        _iconColor = AppStorage(wrappedValue: .default, key(.iconColor))
        _valueColor = AppStorage(wrappedValue: .none, key(.valueColor))
        _value = AppStorage(wrappedValue: true, key(.value))
        _monochrome = AppStorage(wrappedValue: false, key(.monochrome))
        _uploadColor = AppStorage(wrappedValue: .automatic, key(.uploadColor))
        _downloadColor = AppStorage(wrappedValue: .automatic, key(.downloadColor))
    }

    private var input: String { module == .disk ? "Read" : "Download" }
    private var output: String { module == .disk ? "Write" : "Upload" }

    var body: some View {
        pick("Directions", Binding(get: { directions }, set: {
            directions = $0
            if !$0.both { mode = .oneRow }
        }), Speed.Directions.allCases) {
            switch $0 {
            case .input: input
            case .output: output
            case .inputOutput: "\(input), then \(output.lowercased())"
            case .outputInput: "\(output), then \(input.lowercased())"
            }
        }
        pick("Layout", Binding(get: { directions.both ? mode : .oneRow }, set: { mode = $0 }), Speed.Mode.allCases) {
            $0 == .oneRow ? "One row" : "Two rows"
        }.disabled(!directions.both)
        pick("Pictogram", Binding(get: { icon }, set: {
            icon = $0
            if $0 == .none { value = true }
        }), Speed.Pictogram.allCases) { $0 == .chars ? "Characters" : $0.rawValue.capitalized }
        pick("Pictogram position", $iconAlignment, [.left, .right]) { $0.rawValue.capitalized }.disabled(icon == .none)
        pick("Pictogram color", $iconColor, Speed.ColorMode.allCases.filter { $0 != .none }, colorName).disabled(icon == .none)
        toggle("Show value", Binding(get: { icon == .none || value }, set: { value = $0 })).disabled(icon == .none)
        pick("Value alignment", $valueAlignment, Speed.Alignment.allCases) { $0.rawValue.capitalized }.disabled(!value && icon != .none)
        pick("Value color", $valueColor, Speed.ColorMode.allCases, colorName).disabled(!value && icon != .none)
        toggle("Monochrome accent", $monochrome)
        pick("\(output) color", $uploadColor, ChartWidgetOptions.directionColors) { $0.title }.disabled(monochrome)
        pick("\(input) color", $downloadColor, ChartWidgetOptions.directionColors) { $0.title }.disabled(monochrome)
    }

    private func colorName(_ mode: Speed.ColorMode) -> String {
        switch mode {
        case .none: "Widget color"
        case .default: "Color when active"
        case .constant: "Always use direction color"
        case .transparent: "Hide when inactive"
        }
    }

    private func pick<T: Hashable>(_ title: String, _ binding: Binding<T>, _ items: [T], _ name: @escaping (T) -> String) -> some View {
        Group {
            Divider()
            SettingsRow(title: title) {
                Picker(title, selection: notifying(binding)) {
                    ForEach(items, id: \.self) { Text(name($0)).tag($0) }
                }.labelsHidden().fixedSize()
            }
        }
    }

    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        Group {
            Divider()
            SettingsRow(title: title) {
                Toggle(title, isOn: notifying(binding)).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
        }
    }

    private func notifying<T>(_ binding: Binding<T>) -> Binding<T> {
        Binding(get: { binding.wrappedValue }, set: {
            binding.wrappedValue = $0
            NotificationCenter.default.post(name: .modulePreferencesChanged, object: module)
        })
    }
}
