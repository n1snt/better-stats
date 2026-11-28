import Foundation

/// A cached value is a dated snapshot, not a fresh measurement or a counter baseline.
public struct CachedReading<Value: Codable & Sendable>: Codable, Sendable {
    public let date: Date
    public let value: Value
}

/// Keep one cache per reader on its sampling actor. Never pass a failed measurement to `record`.
public struct LastReadingCache<Value: Codable & Sendable>: Sendable {
    private let file: URL
    private var pending: CachedReading<Value>?
    private var lastAttempt: TimeInterval?

    public init(file: URL) { self.file = file }

    public var hasPendingValue: Bool { pending != nil }

    /// Call once at startup. Missing and unreadable are different outcomes.
    public func restore() throws -> CachedReading<Value>? {
        do {
            return try JSONDecoder().decode(CachedReading<Value>.self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    public mutating func record(_ value: Value, interval: TimeInterval, at date: Date = Date()) throws {
        try record(value, interval: interval, at: date, uptime: ProcessInfo.processInfo.systemUptime)
    }

    mutating func record(_ value: Value, interval: TimeInterval, at date: Date, uptime: TimeInterval) throws {
        guard interval.isFinite, interval > 0, date.timeIntervalSinceReferenceDate.isFinite,
              uptime.isFinite, uptime >= 0 else { throw CocoaError(.coderInvalidValue) }
        pending = CachedReading(date: date, value: value)
        if let lastAttempt {
            let elapsed = uptime - lastAttempt
            guard elapsed >= 30, elapsed > 10 * interval else { return }
        }
        lastAttempt = uptime // Throttle failed writes too, e.g. on a full disk.
        try flush()
    }

    /// Force a pending write on quit or after an explicit network-totals reset.
    public mutating func flush() throws {
        guard let pending else { return }
        let data = try JSONEncoder().encode(pending)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        self.pending = nil
    }
}
