import AppKit
import Testing
@testable import PopupUI

// Synthetic first-read states. The row height comes from Stats Modules/CPU/popup.swift.
@Test @MainActor func loadingReservesRealRowHeightWithoutPlaceholderCells() throws {
    _ = NSApplication.shared
    let body = PopupBody()
    body.loadingAnimationsEnabled = true
    let message = "Reading processes…"
    let loading = PopupSection.loading(title: "Top processes", message: message, reservingRows: 3)
    #expect(loading.isLoading && loading.rows.isEmpty)
    let model = PopupModel(sections: [loading])
    body.update(model)
    let view = try #require(body.subviews.last as? PopupLoadingView)
    let stack = try #require(view.subviews.first as? NSStackView)
    let indicator = try #require(stack.views.compactMap { $0 as? NSProgressIndicator }.first)
    let label = try #require(stack.views.compactMap { $0 as? NSTextField }.first)
    #expect(indicator.style == .spinning && indicator.controlSize == .small && indicator.isIndeterminate)
    #expect(!indicator.isHidden)
    #expect(label.accessibilityValue() == message)
    #expect(body.subviews.compactMap { $0 as? PopupValueRow }.isEmpty)
    let height = body.bounds.height
    #expect(height == 96)
    body.update(model)
    #expect(body.subviews.last === view && stack.views.first === indicator)

    let rows = PopupSection(title: "Top processes", rows: [.init("A", nil), .init("B", "1%"), .init("C", "0%")])
    #expect(!rows.isLoading && !PopupSection(title: "Empty").isLoading)
    body.update(.init(sections: [rows]))
    #expect(body.bounds.height == height && view.superview == nil && indicator.isHidden)
    #expect(body.subviews.compactMap { $0 as? PopupValueRow }.count == 3)
}

@Test @MainActor func reduceMotionKeepsLoadingTextAndCloseStopsOutgoingIndicator() throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.main)
    let host = NSWindow(contentRect: NSRect(x: screen.frame.midX, y: screen.frame.midY, width: 30, height: 22),
                        styleMask: .borderless, backing: .buffered, defer: false)
    let anchor = try #require(host.contentView)
    let popup = PopupController(metric: .cpu, onSettings: {})
    var reduced = true
    popup.reduceMotion = { reduced }
    popup.update(.init(sections: [.loading(title: "Temperature", message: "Reading sensors…")]))
    popup.show(below: anchor)
    defer { popup.close() }
    let panel = try #require(NSApp.windows.first { $0.delegate === popup })
    let scroll = try #require(panel.contentView?.subviews.compactMap { $0 as? NSScrollView }.first)
    let body = try #require(scroll.documentView as? PopupBody)
    let loading = try #require(body.subviews.last as? PopupLoadingView)
    let stack = try #require(loading.subviews.first as? NSStackView)
    let label = try #require(stack.views.compactMap { $0 as? NSTextField }.first)
    let indicator = try #require(stack.views.compactMap { $0 as? NSProgressIndicator }.first)
    #expect(!body.loadingAnimationsEnabled && label.stringValue == "Reading sensors…" && !label.isHidden)
    #expect(indicator.isHidden)
    reduced = false
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    #expect(body.loadingAnimationsEnabled == panel.occlusionState.contains(.visible))
    // Headless test sessions may occlude the panel. Exercise the animating retirement path either way.
    body.loadingAnimationsEnabled = true
    #expect(!indicator.isHidden)
    popup.close()
    #expect(indicator.isHidden && !body.loadingAnimationsEnabled && panel.ignoresMouseEvents)
}
