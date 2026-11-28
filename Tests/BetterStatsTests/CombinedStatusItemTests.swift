import AppKit
import MonitoringCore
import StatsUI
import Testing
@testable import BetterStats
@testable import SensorsFeature

// Stats/Views/CombinedView.swift lays enabled widgets edge to edge at default spacing.
@Test @MainActor func combinedSectionsRouteClicksAndKeepTheirWidgetsWhenSplit() throws {
    _ = NSApplication.shared
    var opened: [Metric] = [], anchors: [NSStatusBarButton] = []
    var settingsOpened = false
    let items = StatusItems(open: { opened.append($0); anchors.append($1) }, settings: { _ in settingsOpened = true })
    let metrics: [Metric] = [.cpu, .sensors, .ram]
    items.configure(enabled: metrics, paused: false, styles: [.cpu: .label], colors: [.cpu: .indigo], combined: true)
    let group = try #require(items.combinedItem)
    let anchor = try #require(group.item.button)
    let sections = try #require(anchor.accessibilityChildren() as? [NSButton])
    #expect(sections.map { $0.accessibilityLabel() } == metrics.map(\.rawValue))
    let views = try sections.map { try #require($0.subviews.compactMap { $0 as? MenuBarWidget }.first) }
    #expect(views[0].color == .indigo && views[0].style == .label)
    let originalWidth = group.item.length
    items.update(sensorSample(.watts, 123456789))
    #expect(group.item.length > originalWidth)
    #expect(sections[1].accessibilityValue() as? String == "123456789W")
    var x: CGFloat = 0
    for (section, view) in zip(sections, views) {
        #expect(section.frame.minX == x && section.frame.width == view.intrinsicContentSize.width)
        group.activate(atX: x)
        x = section.frame.maxX
    }
    group.activate(atX: x) // The trailing boundary isn't a module.
    #expect(x == group.item.length && opened == metrics)
    let menu = group.keyboardMenu()
    #expect(menu.items.map(\.title) == metrics.map(\.rawValue))
    menu.performActionForItem(at: 2)
    #expect(sections[1].accessibilityPerformPress())
    #expect(opened.suffix(2) == [.ram, .sensors] && anchors.allSatisfy { $0 === anchor })

    views[0].needsDisplay = false
    items.setColor(.green, for: .sensors)
    #expect(!views[0].needsDisplay && views[1].color == .green)
    items.configure(enabled: [.sensors, .cpu], paused: false, styles: [.cpu: .label], colors: [:], combined: true)
    let reordered = try #require(anchor.accessibilityChildren() as? [NSButton])
    #expect(reordered == [sections[1], sections[0]])
    #expect(reordered[0].frame.minX == 0 && reordered[1].frame.minX == reordered[0].frame.maxX)
    #expect(sections[2].superview == nil)

    items.configure(enabled: metrics, paused: false, styles: [.cpu: .label], colors: [.cpu: .indigo])
    #expect(items.combinedItem == nil)
    let sensorButton = try #require(views[1].superview as? NSStatusBarButton)
    #expect(sensorButton !== anchor && sensorButton.accessibilityValue() as? String == "123456789W")
    sensorButton.performClick(nil)
    #expect(opened.last == .sensors && anchors.last === sensorButton)

    items.configure(enabled: [.sensors], paused: false, styles: [:], colors: [:], combined: true)
    let single = try #require(items.combinedItem?.item.button?.accessibilityChildren() as? [NSButton])
    #expect(single.count == 1 && views[1].superview === single.first)
    items.configure(enabled: metrics, paused: true, styles: [:], colors: [:], combined: true)
    let fallback = try #require(items.settingsItem)
    #expect(items.combinedItem == nil)
    fallback.button?.performClick(nil)
    #expect(settingsOpened)
    items.configure(enabled: [], paused: false, styles: [:], colors: [:], combined: true)
    #expect(items.settingsItem === fallback && items.combinedItem == nil)
    items.configure(enabled: [.ram], paused: false, styles: [:], colors: [:], combined: true)
    #expect(items.settingsItem == nil && items.combinedItem != nil)
}

// Stats Modules/Sensors/values.swift strips C/F from menu values. 0 °C = 32 °F, −40 °C = −40 °F.
@Test @MainActor func sensorMenuConvertsCachedTemperatureAndRejectsInvalidValues() {
    _ = NSApplication.shared
    let widget = MetricWidget(.sensors, style: .mini)
    widget.update(sensorSample(.celsius, 0))
    #expect(widget.view.displayText == "0°")
    widget.temperature = .fahrenheit
    #expect(widget.view.displayText == "32°")
    widget.update(sensorSample(.celsius, -40))
    #expect(widget.view.displayText == "-40°")
    for bad in [Double.nan, .infinity, .greatestFiniteMagnitude] {
        widget.update(sensorSample(.celsius, bad))
        #expect(widget.view.spokenValue == "Unavailable")
    }
    widget.update(.unavailable(.sensors, "Fixture failure"))
    widget.temperature = .celsius
    #expect(widget.view.spokenValue == "Unavailable")
}

private func sensorSample(_ unit: SensorUnit, _ value: Double) -> MetricReading {
    let sensor = SensorReading(key: "fixture", name: "Fixture", unit: unit, value: value, maximumRPM: nil)
    return .sensors(.init(selected: sensor, readings: []))
}
