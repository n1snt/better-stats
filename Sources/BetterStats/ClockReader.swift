import Foundation
import MonitoringCore
import PopupUI

/// Owned by MetricCollector. Formatting, including shared menu/popup values, stays off the main actor.
final class ClockReader {
    private let defaults: UserDefaults
    private let changes: ClockPreferenceChanges
    private var clocks: [SavedClock] = []
    private var enabledNames: [String] = []
    private var popup: [SavedClock] = []
    private var formatters: [UUID: DateFormatter] = [:]
    private var useNTP = false, showCalendar = true, showWeeks = false
    private var ntp: ClockNetworkTime?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.changes = ClockPreferenceChanges(defaults)
    }

    func read(details: Bool) throws -> ModuleSample {
        if changes.consume() { reload() }
        var date: Date? = Date()
        if useNTP && (clocks.contains(where: \.enabled) || (details && (showCalendar || !popup.isEmpty))) {
            if ntp == nil { ntp = ClockNetworkTime() }
            date = ntp?.date()
        } else { ntp = nil }
        return sample(at: date, details: details)
    }

    private func reload() {
        let data = defaults.object(forKey: ClockPreferences.listKey)
        clocks = data == nil ? [.local] : ((data as? Data).flatMap(ClockPreferences.decode) ?? [])
        enabledNames = clocks.filter(\.enabled).map(\.name)
        let hidden = Metric.clock.hiddenPopupSections(in: defaults)
        popup = hidden.contains("Clocks") ? [] : clocks.sorted { $0.popupIndex < $1.popupIndex }.filter(\.popupState)
        formatters.removeAll(keepingCapacity: true)
        useNTP = (defaults.object(forKey: ClockPreferences.ntpKey) as? NSNumber).map {
            CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue
        } ?? false
        if !useNTP { ntp = nil }
        showCalendar = !hidden.contains("Calendar")
        showWeeks = defaults.object(forKey: ClockPreferences.weeksKey) as? Bool ?? false
    }

    private func sample(at date: Date?, details: Bool) -> ModuleSample {
        var times: [UUID: String] = [:]
        if let date {
            for clock in clocks where clock.enabled || (details && !popup.isEmpty && clock.popupState) {
                if formatters[clock.id] == nil {
                    let formatter = DateFormatter()
                    formatter.locale = .current
                    formatter.calendar = NSCalendar(calendarIdentifier: .init(clock.calendar)) as Calendar?
                    formatter.timeZone = clock.timeZone
                    formatter.dateFormat = clock.format
                    formatters[clock.id] = formatter
                }
                if let time = formatters[clock.id]?.string(from: date), !time.isEmpty { times[clock.id] = time }
            }
        }
        let lines = clocks.filter(\.enabled).map { times[$0.id] ?? "—" }
        var sections: [PopupSection] = []
        if details {
            if showCalendar, let date {
                sections.append(PopupSection(month: ClockMonth(date: date, weekNumbers: showWeeks)))
            }
            if !popup.isEmpty {
                sections.append(PopupSection(clocks: popup.map {
                    PopupClock(name: $0.name, time: times[$0.id], date: date, zone: formatters[$0.id]?.timeZone, isLocal: $0.tz == "local")
                }))
            }
            if useNTP && date == nil {
                sections.append(PopupSection(title: "Network time", rows: [PopupRow("Waiting for pool.ntp.org", nil)]))
            }
        }
        return ModuleSample(metric: .clock, text: lines.first, lines: lines, clockNames: enabledNames, sections: sections)
    }
}

/// Only these defaults, or a locale/zone change, invalidate the reader's snapshot.
private final class ClockPreferenceChanges: NSObject {
    private let defaults: UserDefaults
    private let lock = NSLock()
    private var dirty = true
    private let keys = [ClockPreferences.listKey, ClockPreferences.ntpKey, ClockPreferences.calendarKey,
                        ClockPreferences.weeksKey, Metric.clock.hiddenSectionsKey]

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        super.init()
        for key in keys { defaults.addObserver(self, forKeyPath: key, options: [], context: nil) }
        for name in [NSLocale.currentLocaleDidChangeNotification, NSNotification.Name.NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(markDirty), name: name, object: nil)
        }
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
                               context: UnsafeMutableRawPointer?) { markDirty() }
    @objc private func markDirty() { lock.withLock { dirty = true } }
    func consume() -> Bool { lock.withLock { defer { dirty = false }; return dirty } }
    deinit {
        for key in keys { defaults.removeObserver(self, forKeyPath: key) }
        NotificationCenter.default.removeObserver(self)
    }
}
