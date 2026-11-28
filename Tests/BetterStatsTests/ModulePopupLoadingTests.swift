import AppKit
import MonitoringCore
import PopupUI
import Testing
@testable import BetterStats
@testable import CPUFeature
@testable import SensorsFeature

// Fixed, synthetic reads. Stats has process parser fixtures (Tests/RAM.swift), but no popup-loading tests.
@MainActor private struct PopupFixture {
    let popups: ModulePopups
    let host: NSWindow
    let button: NSStatusBarButton

    init(defaults: UserDefaults = .standard) throws {
        popups = ModulePopups(defaults: defaults, settings: { _ in })
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        host = NSWindow(contentRect: NSRect(x: screen.frame.midX, y: screen.frame.midY, width: 30, height: 22),
                        styleMask: .borderless, backing: .buffered, defer: false)
        button = NSStatusBarButton(frame: NSRect(x: 0, y: 0, width: 30, height: 22))
        host.contentView = button
    }

    func open(_ metric: Metric, reading: MetricReading? = nil, limit: Int = 0) throws -> NSView {
        popups.toggle(metric, at: button, reading: reading, processLimit: limit)
        let controller = try #require(popups.visibleController(for: metric))
        let panel = try #require(NSApp.windows.first { $0.delegate === controller })
        return try #require(panel.contentView?.all(NSScrollView.self).first?.documentView)
    }
}

@Test @MainActor func sectionVisibilitySurvivesReopenAndIsIndependentPerModule() throws {
    let name = "tests.popup-sections.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let fixture = try PopupFixture(defaults: defaults)
    let hidden = ["Average load", "Per-core usage", "Top processes", "Summary"]
    defaults.set(hidden, forKey: Metric.cpu.hiddenSectionsKey)
    let cpu = try fixture.open(.cpu, limit: 3)
    #expect(!cpu.labels.contains("Average load") && !cpu.labels.contains("Top processes"))
    #expect(cpu.labels.contains("Usage history"))
    defaults.removeObject(forKey: Metric.cpu.hiddenSectionsKey)
    fixture.popups.refreshDisplayPreferences()
    #expect(cpu.labels.contains("Average load") && cpu.labels.contains("Top processes"))
    defaults.set(Metric.cpu.popupSections, forKey: Metric.cpu.hiddenSectionsKey)
    fixture.popups.refreshDisplayPreferences()
    #expect(cpu.labels.contains("No visible sections"))
    fixture.popups.closeDisabled([])
    let reopened = try fixture.open(.cpu, limit: 3)
    #expect(reopened.labels.contains("No visible sections"))
    let ram = try fixture.open(.ram, limit: 3)
    #expect(ram.labels.contains("Swap") && ram.labels.contains("Top processes"))
    fixture.popups.closeDisabled([])
}

@MainActor private extension NSView {
    func all<T: NSView>(_ type: T.Type) -> [T] {
        subviews.compactMap { $0 as? T } + subviews.flatMap { $0.all(type) }
    }

    var labels: [String] { all(NSTextField.self).map(\.stringValue) }
    var indicators: [NSProgressIndicator] { all(NSProgressIndicator.self) }
}

@Test @MainActor func processSectionFollowsLimitAndSurvivesPeriodicUpdates() throws {
    for metric in [Metric.cpu, .ram] {
        let fixture = try PopupFixture(), popups = fixture.popups
        defer { popups.closeDisabled([]) }
        let body = try fixture.open(metric, limit: 2)
        #expect(body.labels.contains("Top processes") && body.indicators.count == 1)
        let unavailable = MetricReading.unavailable(metric, "Synthetic failed read")
        popups.update(unavailable)
        #expect(body.indicators.count == 1)

        let value = metric == .cpu ? "17%" : "19 MB"
        let row = PopupRow("Fixture process", value)
        popups.setProcesses([row], for: metric)
        #expect(body.indicators.isEmpty)
        popups.update(unavailable)
        #expect(body.labels.contains(row.label) && body.labels.contains(value))
        #expect(body.indicators.isEmpty)

        popups.setProcessLimit(0, for: metric)
        popups.setProcesses([row], for: metric) // A late result must not undo the setting.
        #expect(!body.labels.contains("Top processes") && !body.labels.contains(row.label))
        #expect(body.indicators.isEmpty)
        popups.setProcessLimit(1, for: metric)
        #expect(body.indicators.count == 1)
        popups.setProcesses([], for: metric)
        #expect(body.indicators.isEmpty && body.labels.contains("No processes"))

        popups.toggle(metric, at: fixture.button, reading: nil, processLimit: 0)
        #expect(!popups.isVisible(metric))
        let disabled = try fixture.open(metric)
        #expect(disabled.indicators.isEmpty && !disabled.labels.contains("Top processes"))
    }
}

@Test @MainActor func cpuDetailReadsSeparateWarmupFromFailure() throws {
    let fixture = try PopupFixture(), popups = fixture.popups
    defer { popups.closeDisabled([]) }
    let body = try fixture.open(.cpu)
    func detail(_ name: String) -> String? {
        body.all(NSView.self).first { $0.accessibilityLabel() == name }?.accessibilityValue() as? String
    }
    #expect(detail("Temperature") == "Loading…")
    let reading = MetricReading.unavailable(.cpu, "Synthetic missing CPU ticks")
    popups.update(reading, details: .init(temperatureCelsius: nil, frequency: .collecting, limits: nil))
    #expect(detail("Temperature") == "Unavailable")
    #if arch(arm64)
    #expect(detail("Frequency") == "Loading…")
    let frequencies = CPUFrequencySample(valueMHz: 2400, eCoreMHz: nil, pCoreMHz: 2400, sCoreMHz: nil)
    popups.update(reading, details: .init(temperatureCelsius: nil, frequency: .measured(frequencies), limits: nil))
    #expect(detail("Frequency") == "2400 MHz")
    popups.update(reading, details: .init(temperatureCelsius: nil, frequency: .measured(nil), limits: nil))
    #expect(detail("Frequency") == "Unavailable")
    #else
    #expect(detail("Frequency") == nil)
    #endif
}

@Test @MainActor func sensorsWaitForDetailsEvenWithACachedSample() throws {
    let fixture = try PopupFixture(), popups = fixture.popups
    defer { popups.closeDisabled([]) }
    let sensor = SensorReading(key: "PSTR", name: "Fixture system power", unit: .watts, value: 42, maximumRPM: nil)
    let sample = MetricReading.sensors(.init(selected: sensor, readings: [sensor]))
    popups.closeDisabled([.sensors])
    let body = try fixture.open(.sensors, reading: sample)
    #expect(body.labels.contains(sensor.name) && !body.labels.contains("Power"))
    #expect(body.indicators.count == 1)
    popups.update(sample, sensorDetailsLoaded: false)
    #expect(!body.labels.contains("Power") && body.indicators.count == 1)
    popups.update(sample, sensorDetailsLoaded: true)
    #expect(body.labels.contains("Power") && body.indicators.isEmpty)

    // AppDelegate closes disabled modules (including all modules on sleep), then enables them on wake.
    popups.closeDisabled([])
    #expect(!popups.isVisible(.sensors))
    popups.closeDisabled([.sensors])
    let reopened = try fixture.open(.sensors, reading: sample)
    #expect(!reopened.labels.contains("Power") && reopened.indicators.count == 1)
    let failure = MetricReading.unavailable(.sensors, "Synthetic sensor read failure")
    popups.update(failure, sensorDetailsLoaded: false)
    #expect(reopened.indicators.count == 1)
    popups.update(failure, sensorDetailsLoaded: true)
    #expect(reopened.indicators.isEmpty && reopened.labels.contains("Sensor readings unavailable"))
    let field = try #require(reopened.all(NSTextField.self).first { $0.accessibilityLabel() == "Sensor readings unavailable" })
    #expect(field.accessibilityValue() == "Unavailable")
}

@Test @MainActor func networkMetadataLoadsIndependentlyOfBandwidth() throws {
    let fixture = try PopupFixture(), popups = fixture.popups
    defer { popups.closeDisabled([]) }
    let body = try fixture.open(.network)
    #expect(body.labels.contains("Connection details") && body.indicators.count == 1)
    let failure = MetricReading.unavailable(.network, "Synthetic bandwidth read failure")
    popups.update(failure)
    #expect(body.indicators.count == 1)
    popups.setExtraRows([PopupRow("Local IPv4", "192.0.2.31")], for: .network)
    popups.update(failure)
    #expect(body.labels.contains("192.0.2.31") && body.indicators.isEmpty)
    popups.toggle(.network, at: fixture.button, reading: nil, processLimit: 0)
    let reopened = try fixture.open(.network)
    #expect(!reopened.labels.contains("192.0.2.31") && reopened.indicators.count == 1)
    popups.setExtraRows([PopupRow("Local IPv4", nil)], for: .network)
    let field = try #require(reopened.all(NSTextField.self).first { $0.accessibilityLabel() == "Local IPv4" })
    #expect(reopened.indicators.isEmpty && field.accessibilityValue() == "Unavailable")
}
