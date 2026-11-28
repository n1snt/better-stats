import AppKit
import Testing
@testable import PopupUI

// Stats Kit/constants.swift, Kit/helpers.swift and Modules/CPU/popup.swift:
// 264 pt content plus 8 pt margins, 30 pt section title, 70 pt chart and 22 pt rows.
@Test @MainActor func compactPopupRendersLongValuesInsideItsGutters() throws {
    _ = NSApplication.shared
    let address = "2001:db8:0012:3456:789a:bcde:f012:3456"
    let body = PopupBody()
    // A long selected-sensor name and address exercise both kinds of truncation.
    body.update(.init(sections: [.init(title: "Selected temperature sensor on the second primary processor cluster",
                                       rows: [.init("Local IPv6", address), .init("Total download", "42 MB")],
                                       chart: .init(samples: [0, 1, nil, 0.5], capacity: 4))]))
    let host = NSWindow(contentRect: body.bounds, styleMask: .borderless, backing: .buffered, defer: false)
    host.contentView = body
    body.layoutSubtreeIfNeeded()
    let bitmap = try #require(body.bitmapImageRepForCachingDisplay(in: body.bounds))
    body.cacheDisplay(in: body.bounds, to: bitmap)
    #expect(bitmap.pixelsWide > 0 && bitmap.pixelsHigh > 0)

    let heading = try #require(body.subviews.first)
    let sectionTitle = try #require(heading.subviews.compactMap { $0 as? NSTextField }.first)
    #expect(body.bounds.width == 280)
    let chart = try #require(body.subviews.compactMap { $0 as? HistoryView }.first)
    #expect(heading.frame.height == 30)
    #expect(sectionTitle.frame.minX == 4)
    #expect(heading.bounds.contains(sectionTitle.frame))
    let headingTextWidth = sectionTitle.attributedStringValue.size().width
    #expect(sectionTitle.frame.width < headingTextWidth)
    #expect(chart.frame.minY == heading.frame.maxY + 2)
    #expect(chart.frame.height == 70)
    #expect(chart.frame.minX == body.bounds.width - chart.frame.maxX)
    #expect(chart.frame.minX > heading.frame.minX)

    let rows = Array(body.subviews.suffix(2))
    #expect(rows[0].frame.minY >= chart.frame.maxY + 2)
    for row in rows {
        let fields = row.subviews.compactMap { $0 as? NSTextField }
        try #require(fields.count == 2)
        let label = body.convert(fields[0].bounds, from: fields[0])
        let value = body.convert(fields[1].bounds, from: fields[1])
        #expect(row.frame.height == 22)
        #expect(abs(label.minY + fields[0].firstBaselineOffsetFromTop -
                    (value.minY + fields[1].firstBaselineOffsetFromTop)) <= 1)
        #expect(value.minX - label.maxX >= 4)
        #expect(label.minX == body.bounds.width - value.maxX)
        #expect(label.width >= fields[0].intrinsicContentSize.width)
        #expect(value.width > 0)
        if fields[1].stringValue == address {
            #expect(value.width < fields[1].attributedStringValue.size().width)
            #expect(fields[1].toolTip == address)
        }
    }
}

@Test @MainActor func processIconsFollowIdentitiesNotSlotOrder() throws {
    _ = NSApplication.shared
    let body = PopupBody(), image = NSImage(size: NSSize(width: 16, height: 16))
    var lookedUp: [Int32] = []
    body.loadIcon = { pid in
        lookedUp.append(pid)
        return pid == 11 ? image : nil
    }
    func update(_ ids: [Int32?]) {
        body.update(.init(sections: [.init(title: "Top processes", rows: ids.map { .init("Process", "10%", processID: $0) })]))
    }
    func slots() -> [NSImageView] {
        body.subviews.flatMap { $0.subviews.compactMap { $0 as? NSImageView } }
    }
    update([nil, nil])
    #expect(lookedUp.isEmpty && slots().isEmpty)
    update([11, 22])
    update([22, 11])
    body.layoutSubtreeIfNeeded()
    let icons = slots()
    try #require(icons.count == 2)
    #expect(icons[0].image == nil)
    #expect(icons[1].image === image)
    #expect(icons.allSatisfy { $0.frame.size == NSSize(width: 12, height: 12) })
    #expect(lookedUp == [11, 22])
    update([11])
    update([11, 22])
    #expect(lookedUp == [11, 22, 22])
}

@Test @MainActor func popupHeaderControlsLeaveACenteredTitleAndDragArea() throws {
    _ = NSApplication.shared
    let controller = PopupController(metric: .network, onSettings: {})
    let header = PopupHeader(title: "Network", target: controller, width: 264)
    let title = try #require(header.subviews.compactMap { $0 as? NSTextField }.first)
    let buttons = header.subviews.compactMap { $0 as? NSButton }
    try #require(buttons.count == 3)
    #expect(buttons.map { $0.accessibilityLabel() } == ["Open Activity Monitor", "Pin popup", "Open settings"])
    for width: CGFloat in [264, 220] {
        header.setFrameSize(NSSize(width: width, height: PopupHeader.height))
        #expect(title.frame.minX - buttons[1].frame.maxX == 4)
        #expect(title.frame.midX == header.bounds.midX)
        #expect(buttons[2].frame.minX - title.frame.maxX >= 4)
        #expect(abs(title.frame.midY - header.bounds.midY) <= 0.5)
        #expect(buttons[0].frame.minX == width - buttons[2].frame.maxX)
        #expect(buttons.allSatisfy {
            $0.frame.size == NSSize(width: 32, height: 42) && $0.image != nil && $0.symbolConfiguration != nil
        })
    }
    header.setPinned(true)
    #expect(buttons.map { $0.accessibilityLabel() } == ["Close popup", "Unpin popup", "Open settings"])
}

@Test @MainActor func tallSensorListScrollsToLastRowWithoutMovingHeader() throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.main)
    let host = NSWindow(contentRect: NSRect(x: screen.frame.midX, y: screen.frame.maxY - 22, width: 32, height: 22),
                        styleMask: .borderless, backing: .buffered, defer: false)
    let anchor = try #require(host.contentView)
    let controller = PopupController(metric: .sensors, onSettings: {})
    let count = Int(screen.visibleFrame.height / 22) + 10
    controller.update(.init(sections: [.init(title: "Temperature", rows: (0..<count).map { .init("Sensor \($0)", "32°C") })]))
    controller.show(below: anchor)
    defer { controller.close() }
    let panel = try #require(NSApp.windows.first { $0.title == "Sensors" && $0.delegate === controller })
    let content = try #require(panel.contentView)
    let scroll = try #require(content.subviews.compactMap { $0 as? NSScrollView }.first)
    let header: NSView
    #if compiler(>=6.2)
    if #available(macOS 26, *) {
        let glass = try #require(content.subviews.compactMap { $0 as? NSGlassEffectView }.first)
        let controls = try #require(glass.contentView as? PopupHeader)
        content.layoutSubtreeIfNeeded()
        #expect(controls.frame.size == glass.frame.size)
        #expect(glass.style == .regular && glass.tintColor == nil)
        #expect(glass.cornerRadius == glass.frame.height / 2)
        header = glass
    } else {
        header = try #require(content.subviews.compactMap { $0 as? PopupHeader }.first)
    }
    #else
    header = try #require(content.subviews.compactMap { $0 as? PopupHeader }.first)
    #endif
    let doc = try #require(scroll.documentView)
    let headerFrame = header.frame
    #expect(headerFrame.minX == 8 && content.bounds.maxX - headerFrame.maxX == 8)
    #expect(content.bounds.maxY - headerFrame.maxY == 8)
    #expect(panel.frame.height <= screen.visibleFrame.height)
    #expect(scroll.documentVisibleRect.minY == 0)
    #expect(scroll.frame.maxY < header.frame.minY)
    let last = try #require(doc.subviews.last)
    #expect(!scroll.documentVisibleRect.intersects(last.frame))
    doc.scrollToVisible(last.frame)
    #expect(scroll.documentVisibleRect.contains(last.frame))
    #expect(header.frame == headerFrame)
}

@Test @MainActor func summaryReusesItsSpaceBeforeSections() throws {
    _ = NSApplication.shared
    let body = PopupBody()
    let sections = [PopupSection(title: "Details", rows: [.init("System", "12%")])]
    let summary = PopupSummary(title: "CPU usage", usage: 0.2, segments: [], details: [])
    body.update(.init(sections: sections, summary: summary))
    let dashboard = try #require(body.subviews.first as? PopupSummaryView)
    #expect(dashboard.frame == NSRect(x: 8, y: 0, width: 264, height: 90))
    #expect(body.subviews[1].frame.minY == dashboard.frame.maxY)
    body.update(.init(sections: sections, summary: summary))
    #expect(body.subviews.first === dashboard)
    body.update(.init(sections: sections))
    #expect(body.subviews.first?.frame.minY == 0 && dashboard.superview == nil)
}
