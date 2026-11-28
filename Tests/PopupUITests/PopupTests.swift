import AppKit
import Testing
@testable import PopupUI

// Synthetic screen, rows and samples. Dimensions come from Kit/constants.swift in Stats.
@Test func boundedChartPreservesMissingSamples() {
    let chart = PopupChart(samples: [20, .nan, 0, .infinity, nil, -2], capacity: 5)
    #expect(chart.samples == [nil, 0, nil, nil, -2])
    #expect(PopupChart(samples: [1, 2], capacity: 0).samples == [2])
    #expect(PopupChart(samples: [], capacity: .max).capacity == 1024)
}

@Test @MainActor func panelFitsAnchorDisplay() {
    let screen = NSRect(x: -1280, y: 20, width: 1280, height: 800)
    let result = PopupController.frame(at: NSPoint(x: -100, y: 850), bodyHeight: 1000, screen: screen)
    #expect(result == NSRect(x: -283, y: 20, width: 280, height: 800))
    let normal = PopupController.frame(at: NSPoint(x: -650, y: 820), bodyHeight: 74, screen: screen)
    #expect(normal == NSRect(x: -790, y: 688, width: 280, height: 132))
}

@Test @MainActor func bodyReusesRowsAndReplacesAStaleValue() throws {
    _ = NSApplication.shared
    let body = PopupBody()
    func model(_ value: String?) -> PopupModel {
        .init(sections: [.init(title: "Details", rows: [.init("Usage", value)])])
    }
    body.update(model("12%"))
    let pair = try #require(body.subviews.last as? NSStackView)
    let field = try #require(pair.arrangedSubviews.last as? NSTextField)
    #expect(field.stringValue == "12%")
    #expect(body.frame.size == NSSize(width: 264, height: 52))
    body.update(model(nil))
    #expect(pair === body.subviews.last)
    #expect(field.stringValue == "—")
    #expect(field.accessibilityValue() == "Unavailable")
}

@Test @MainActor func pinKeepsWindowUntilExplicitClose() throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.main)
    let host = NSWindow(contentRect: NSRect(x: screen.frame.midX, y: screen.frame.midY, width: 30, height: 22),
                        styleMask: .borderless, backing: .buffered, defer: false)
    let anchor = try #require(host.contentView)
    var visibility: [Bool] = [], settings = 0, quit = 0
    let popup = PopupController(title: "CPU", onSettings: { settings += 1 }, onQuit: { quit += 1 },
                                onVisibilityChanged: { visibility.append($0) })
    popup.update(.init(sections: [.init(title: "Usage history", chart: .init(samples: [5, nil, 10]))]))
    #expect(!popup.isVisible)
    popup.show(below: anchor)
    #expect(popup.isVisible)
    popup.togglePin()
    popup.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
    popup.openSettings()
    #expect(settings == 1 && popup.isVisible)
    popup.quitApp()
    #expect(quit == 1)
    popup.activityOrClose()
    #expect(!popup.isVisible && !popup.isPinned)
    popup.toggle(below: anchor)
    popup.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
    #expect(visibility == [true, false, true, false])
}
