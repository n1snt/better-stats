import AppKit
import MonitoringCore
import Testing
@testable import PopupUI

@Test @MainActor func legendUsesSavedBreakdownColorsWithoutASummary() throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(PopupSummary.Color.purple.rawValue, forKey: "RAM_wiredColor")
    defaults.set(PopupSummary.Color.monochrome.rawValue, forKey: "RAM_freeColor")
    let raw = PopupSection(title: "Memory breakdown", rows: ["App", "Wired", "Compressed", "Free"].map {
        PopupRow($0, nil)
    })
    let section = try #require(PopupModel(sections: [raw]).applying(.init(.ram, defaults: defaults)).sections.first)
    #expect(section.rows.map(\.legendColor) == [.blue, .purple, .pink, .monochrome])
    let row = PopupValueRow()
    row.update(section.rows[1])
    let swatch = try #require(row.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == "●" })
    #expect(swatch.textColor == .systemPurple)
}
