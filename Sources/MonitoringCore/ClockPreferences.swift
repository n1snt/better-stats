import Foundation

public struct SavedClock: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var format: String
    public var tz: String
    public var calendar: String
    public var enabled: Bool
    public var popupState: Bool
    public var popupIndex: Int

    public init(id: UUID = UUID(), name: String, format: String = "yyyy-MM-dd HH:mm:ss",
                tz: String = "local", calendar: String = "gregorian", enabled: Bool = true,
                popupState: Bool = true, popupIndex: Int = 0) {
        self.id = id
        self.name = name
        self.format = format
        self.tz = tz
        self.calendar = calendar
        self.enabled = enabled
        self.popupState = popupState
        self.popupIndex = popupIndex
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: values.decode(UUID.self, forKey: .id), name: values.decode(String.self, forKey: .name),
                      format: values.decode(String.self, forKey: .format), tz: values.decode(String.self, forKey: .tz),
                      calendar: values.decodeIfPresent(String.self, forKey: .calendar) ?? "gregorian",
                      enabled: values.decodeIfPresent(Bool.self, forKey: .enabled) ?? true,
                      popupState: values.decodeIfPresent(Bool.self, forKey: .popupState) ?? true,
                      popupIndex: values.decodeIfPresent(Int.self, forKey: .popupIndex) ?? 0)
    }

    public static let local = SavedClock(id: UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1)), name: "Local time")
    public static let offsets = ["-12", "-11", "-10", "-9", "-8", "-7", "-6", "-5", "-4:30", "-4",
                                 "-3:30", "-3", "-2", "-1", "0", "1", "2", "3", "3:30", "4", "4:30",
                                 "5", "5:30", "5:45", "6", "6:30", "7", "8", "9", "9:30", "10",
                                 "10:30", "11", "12", "13", "14"]
    public static let calendars = [
        "gregorian", "buddhist", "chinese", "coptic", "ethiopic", "ethioaa", "hebrew", "iso8601", "indian",
        "islamic", "islamic-civil", "japanese", "persian", "roc", "islamic-tbla", "islamic-umalqura",
        "bangla", "gujarati", "kannada", "malayalam", "marathi", "odia", "tamil", "telugu", "vikram", "dangi", "vietnamese"
    ].filter { NSCalendar(calendarIdentifier: .init($0)) != nil }

    public var timeZone: TimeZone? {
        if tz == "local" { return .current }
        if Self.offsets.contains(tz) {
            let parts = tz.split(separator: ":")
            guard let hours = Int(parts[0]) else { return nil }
            guard let minutes = parts.count == 2 ? Int(parts[1]) : 0 else { return nil }
            return TimeZone(secondsFromGMT: (abs(hours) * 3600 + minutes * 60) * (tz.hasPrefix("-") ? -1 : 1))
        }
        return TimeZone(identifier: tz)
    }

    public var isValid: Bool {
        func valid(_ text: String) -> Bool {
            (1...128).contains(text.utf8.count) && !text.trimmingCharacters(in: .whitespaces).isEmpty
                && text.rangeOfCharacter(from: .controlCharacters) == nil
        }
        return valid(name) && valid(format) && valid(tz) && timeZone != nil
            && Self.calendars.contains(calendar) && (0..<ClockPreferences.limit).contains(popupIndex)
    }
}

public enum ClockPreferences {
    public static let listKey = "Clock_list"
    public static let ntpKey = "Clock_ntpSync"
    public static let calendarKey = "Clock_calendar"
    public static let weeksKey = "Clock_calendarWeekNumbers"
    public static let limit = 64

    /// Distinguish an explicit empty list from missing preferences and from a damaged backup.
    public static func decode(_ data: Data) -> [SavedClock]? {
        guard data.count <= 128 * 1024, let clocks = try? JSONDecoder().decode([SavedClock].self, from: data),
              clocks.count <= limit, clocks.allSatisfy(\.isValid),
              Set(clocks.map(\.id)).count == clocks.count else { return nil }
        return clocks
    }
}
