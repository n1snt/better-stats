import Foundation

public struct SpeedWidgetOptions: Equatable, Sendable {
    public enum Pictogram: String, CaseIterable, Sendable { case none, dots, arrows, chars }
    public enum Mode: String, CaseIterable, Sendable { case oneRow, twoRows }
    public enum Directions: String, CaseIterable, Sendable {
        case outputInput = "oi", inputOutput = "io", input = "i", output = "o"
        public var both: Bool { self == .outputInput || self == .inputOutput }
    }
    public enum Alignment: String, CaseIterable, Sendable { case left, center, right }
    public enum ColorMode: String, CaseIterable, Sendable { case none, `default`, transparent, constant }
    public enum Key: String, CaseIterable, Sendable {
        case displayValue, mode, icon, iconAlignment, iconColor, value, valueColor, valueAlignment
        case monochrome, uploadColor, downloadColor

        public func key(_ module: WidgetModule) -> String { "\(module.rawValue)_speed_\(rawValue)" }
        /// nil denotes a boolean property-list value.
        public var choices: [String]? {
            switch self {
            case .displayValue: Directions.allCases.map(\.rawValue)
            case .mode: Mode.allCases.map(\.rawValue)
            case .icon: Pictogram.allCases.map(\.rawValue)
            case .iconAlignment: [Alignment.left.rawValue, Alignment.right.rawValue]
            case .valueAlignment: Alignment.allCases.map(\.rawValue)
            case .iconColor: ColorMode.allCases.filter { $0 != .none }.map(\.rawValue)
            case .valueColor: ColorMode.allCases.map(\.rawValue)
            case .uploadColor, .downloadColor: ChartWidgetOptions.directionColors.map(\.rawValue)
            case .value, .monochrome: nil
            }
        }
    }

    public let directions: Directions
    public let mode: Mode
    public let icon: Pictogram
    public let iconAlignment, valueAlignment: Alignment
    public let iconColor, valueColor: ColorMode
    public let value, monochrome: Bool
    public let uploadColor, downloadColor: WidgetColor

    public init(_ module: WidgetModule, in defaults: UserDefaults) {
        func read<T: RawRepresentable>(_ key: Key, _ initial: T) -> T where T.RawValue == String {
            guard let raw = defaults.object(forKey: key.key(module)) as? String, key.choices?.contains(raw) == true else { return initial }
            return T(rawValue: raw) ?? initial
        }
        func flag(_ key: Key, _ initial: Bool) -> Bool {
            guard let n = defaults.object(forKey: key.key(module)) as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return initial }
            return n.boolValue
        }
        let reversed = defaults.bool(forKey: WidgetOption.reverseOrder.key(for: module, style: .speed))
        directions = read(.displayValue, reversed ? .inputOutput : .outputInput)
        mode = directions.both ? read(.mode, .twoRows) : .oneRow
        icon = read(.icon, module == .disk ? .chars : .dots)
        iconAlignment = read(.iconAlignment, .left)
        valueAlignment = read(.valueAlignment, .right)
        iconColor = read(.iconColor, .default)
        valueColor = read(.valueColor, .none)
        value = icon == .none || flag(.value, true)
        monochrome = flag(.monochrome, false)
        uploadColor = read(.uploadColor, .automatic)
        downloadColor = read(.downloadColor, .automatic)
    }
}
