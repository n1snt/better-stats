import Foundation

/// Fields used by Stats Modules/RAM/main.swift. Only fields in the chosen template are formatted.
public struct RAMWidgetText: Equatable, Sendable {
    public static let key = "RAM_textWidgetValue"
    public static let defaultFormat = "$mem.used/$mem.total ($pressure.value)"
    public static func isValid(_ format: String) -> Bool {
        format.utf8.count <= 256 && format.rangeOfCharacter(from: .controlCharacters) == nil
    }

    @MainActor private static let memory: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        return formatter
    }()

    @MainActor public static func bytes(_ bytes: Int64) -> String? {
        guard bytes >= 0 else { return nil }
        return bytes == 0 ? "0 KB" : memory.string(fromByteCount: bytes)
    }

    public enum Size: String, Sendable {
        case total = "$mem.total", used = "$mem.used", free = "$mem.free", active = "$mem.active", inactive = "$mem.inactive"
        case wired = "$mem.wired", compressed = "$mem.compressed", app = "$mem.app", cache = "$mem.cache"
        case swapTotal = "$swap.total", swapUsed = "$swap.used", swapFree = "$swap.free"
    }

    let sizes: [Size: Int64]
    let swapins, swapouts: UInt64
    let pressure: WidgetPressure?
    let percentage: Int?

    public init(sizes: [Size: Int64], swapins: UInt64, swapouts: UInt64, pressure: WidgetPressure?, percentage: Int?) {
        self.sizes = sizes
        self.swapins = swapins
        self.swapouts = swapouts
        self.pressure = pressure
        self.percentage = percentage
    }

    struct Format: Equatable {
        private static let variables = try! NSRegularExpression(pattern: #"\$[a-zA-Z0-9_]+(?:\.[a-zA-Z0-9_]+)?"#)
        private enum Part: Equatable { case literal(String), size(Size), variable(String) }
        private var parts = [Part]()

        init(_ format: String) {
            let source = (RAMWidgetText.isValid(format) ? format : RAMWidgetText.defaultFormat) as NSString
            var start = 0
            for match in Self.variables.matches(in: source as String, range: NSRange(location: 0, length: source.length)) {
                if match.range.location > start {
                    parts.append(.literal(source.substring(with: NSRange(location: start, length: match.range.location - start))))
                }
                let token = source.substring(with: match.range)
                parts.append(Size(rawValue: token).map(Part.size) ?? .variable(token))
                start = NSMaxRange(match.range)
            }
            if start < source.length { parts.append(.literal(source.substring(from: start))) }
        }

        @MainActor func render(_ fields: RAMWidgetText) -> String {
            parts.map { part in
                switch part {
                case let .literal(text): return text
                case let .size(key):
                    return fields.sizes[key].flatMap(RAMWidgetText.bytes) ?? "—"
                case let .variable(key):
                    switch key {
                    case "$mem.swapins": return String(fields.swapins)
                    case "$mem.swapouts": return String(fields.swapouts)
                    case "$pressure.level": return fields.pressure.map { String($0.rawValue) } ?? "—"
                    case "$pressure.value": return fields.pressure.map { String(describing: $0) } ?? "—"
                    case "$pressure.percentage": return fields.percentage.flatMap { (0...100).contains($0) ? "\($0)%" : nil } ?? "—"
                    default: return key
                    }
                }
            }.joined()
        }
    }
}
