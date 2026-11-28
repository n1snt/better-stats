import AppKit
import MonitoringCore
import Testing
@testable import PopupUI

// Key names and the five history lengths come from Stats Kit/types.swift and Modules/*/popup.swift.
// Samples are synthetic so gaps, old values and differently scaled series are distinguishable.
@Test func popupChartPreferencesUseTheOwningMetricAndSeries() throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(3, forKey: "Network_chartHistory")
    defaults.set("secondGreen", forKey: "Network_uploadColor")
    defaults.set("pink", forKey: "Network_downloadColor")
    defaults.set(true, forKey: "Network_reverseOrder")
    defaults.set("fixed", forKey: "Network_chartScale")
    defaults.set(2, forKey: "Network_chartFixedScale")
    defaults.set("KB", forKey: "Network_chartFixedScaleSize")
    defaults.set(60, forKey: "Disk_chartHistory")
    let model = PopupModel(sections: [
        .init(title: "Received", chart: .init(samples: [1, 0, nil, 3_000], unit: " B/s")),
        .init(title: "Sent", chart: .init(samples: [2, 5, .infinity, 900], unit: " B/s", secondary: true))
    ])
    let network = model.applying(PopupPreferences(.network, defaults: defaults))
    #expect(network.sections.map(\.title) == ["Sent", "Received"])
    let sent = try #require(network.sections[0].chart)
    #expect(sent.samples == [5, nil, 900] && sent.color == .green)
    let received = try #require(network.sections[1].chart)
    #expect(received.samples == [0, nil, 3_000] && received.color == .pink)
    let range = try #require(received.plotRange)
    #expect(range == 0...2_000)
    #expect(received.heightFraction(3_000, in: range) == 1)
    let disk = model.applying(PopupPreferences(.disk, defaults: defaults))
    #expect(disk.sections[0].chart?.color == .blue)
    #expect(disk.sections[0].chart?.capacity == 60)
    #expect(disk.sections[1].chart?.samples == [2, 5, nil, 900])
    let onlySent = PopupModel(sections: [model.sections[1]]).applying(PopupPreferences(.network, defaults: defaults))
    #expect(onlySent.sections[0].chart == sent)
    var inBits = PopupChart(samples: [-1, 8_000], unit: " b/s")
    inBits.apply(PopupPreferences(.network, defaults: defaults))
    #expect(inBits.plotRange == 0...16_000 && inBits.samples == [nil, 8_000])
}

@Test func usageScaleAndBreakdownDoNotChangeTheMeasurement() throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set("square", forKey: "CPU_lineChartScale")
    defaults.set("secondPurple", forKey: "CPU_userColor")
    defaults.set("secondGreen", forKey: "CPU_idleColor")
    let model = PopupModel(sections: [.init(title: "Usage history", chart: .init(samples: [10, nil, 40], unit: "%"))],
                           summary: .init(title: "Usage", usage: 0.4, segments: [.init(0.1, .red), .init(0.3, .blue)], details: []))
    let styled = model.applying(PopupPreferences(.cpu, defaults: defaults))
    let chart = try #require(styled.sections[0].chart)
    let range = try #require(chart.plotRange)
    #expect(range == 0...40 && chart.heightFraction(10, in: range) == 0.5)
    #expect(chart.samples == [10, nil, 40])
    #expect(styled.summary?.usage == 0.4)
    #expect(styled.summary?.segments == [.init(0.1, .red), .init(0.3, .purple)])
    #expect(styled.summary?.remainingColor == .green)
    #expect(PopupChart(samples: [-1, 101, 0], unit: "%").samples == [nil, nil, 0])
    defaults.set("logarithmic", forKey: "CPU_lineChartScale")
    let logChart = try #require(model.applying(PopupPreferences(.cpu, defaults: defaults)).sections[0].chart)
    #expect(logChart.heightFraction(0.5, in: range) == 0)
    #expect(abs(logChart.heightFraction(10, in: range) - log(10.0) / log(40.0)) < 1e-10)
}

@Test @MainActor func existingPanelAppliesPinPreferenceWithoutMovingItsHeader() throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let screen = try #require(NSScreen.main)
    let host = NSWindow(contentRect: NSRect(x: screen.frame.midX, y: screen.frame.midY, width: 24, height: 22),
                        styleMask: .borderless, backing: .buffered, defer: false)
    let anchor = try #require(host.contentView)
    let popup = PopupController(metric: .clock, defaults: defaults, onSettings: {})
    popup.reduceMotion = { true }
    popup.show(below: anchor)
    defer { popup.close() }
    let window = try #require(NSApp.windows.first { $0.delegate === popup })
    let frame = window.frame
    defaults.set(true, forKey: "Clock_popup_openPinned")
    popup.refreshPreferences()
    #expect(popup.isPinned && window.frame == frame)
    popup.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
    #expect(popup.isVisible)
    popup.close()
    popup.show(below: anchor)
    #expect(popup.isPinned)
}

@Test @MainActor func unchangedSamplesRepaintWhenChartColorChanges() throws {
    _ = NSApplication.shared
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(2, forKey: "GPU_lineChartHistory")
    let view = HistoryView(frame: NSRect(x: 0, y: 0, width: 140, height: 60))
    let host = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
    host.contentView = view
    var chart = PopupChart(samples: [50, 50], unit: "%")

    func centerPixel(_ color: PopupPreferences.Color) throws -> NSColor {
        defaults.set(color.rawValue, forKey: "GPU_chartColor")
        chart.apply(PopupPreferences(.gpu, defaults: defaults))
        view.update(chart, title: "History")
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        return try #require(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)?.usingColorSpace(.sRGB))
    }
    let red = try centerPixel(.red)
    #expect(red.redComponent > red.blueComponent)
    let blue = try centerPixel(.blue)
    #expect(blue.blueComponent > blue.redComponent)
    #expect(view.accessibilityValue() as? String == "50%")
}
