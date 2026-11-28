import AppKit

@MainActor
final class PopupBody: NSView {
    static let width: CGFloat = 280
    static let gutter: CGFloat = 8
    override var isFlipped: Bool { true }

    private struct Section {
        let heading: PopupSectionHeading
        let chart: HistoryView?
        let rows: [PopupValueRow]
    }
    private var sections: [Section] = []
    private var summaryView: PopupSummaryView?
    private var processIcons: [Int32: NSImage?] = [:]
    var loadIcon: (Int32) -> NSImage? = { NSRunningApplication(processIdentifier: $0)?.icon }

    /// Reuse controls for changing values and labels, including reordered process lists.
    func update(_ model: PopupModel) {
        var identitiesChanged = false
        let sectionsChanged = sections.count != model.sections.count || zip(sections, model.sections).contains {
            $0.rows.count != $1.rows.count || ($0.chart == nil) != ($1.chart == nil)
        }
        if sectionsChanged || (summaryView == nil) != (model.summary == nil) {
            rebuild(model)
            identitiesChanged = !processIcons.isEmpty
        }
        if let summary = model.summary { summaryView?.update(summary) }
        for (section, data) in zip(sections, model.sections) {
            section.heading.update(data.title)
            if let chart = data.chart { section.chart?.update(chart, title: data.title) }
            for (view, row) in zip(section.rows, data.rows) {
                if view.processID != row.processID { identitiesChanged = true }
                view.update(row)
            }
        }
        if identitiesChanged {
            var current: [Int32: NSImage?] = [:]
            for section in sections {
                for row in section.rows {
                    guard let id = row.processID else { continue }
                    let icon = current[id] ?? processIcons[id] ?? loadIcon(id)
                    current.updateValue(icon, forKey: id) // Cache missing daemon icons too.
                    row.setIcon(icon)
                }
            }
            processIcons = current
        }
    }

    private func rebuild(_ model: PopupModel) {
        subviews.forEach { $0.removeFromSuperview() }
        if frame.width == 0 { setFrameSize(NSSize(width: Self.width, height: 0)) }
        var y: CGFloat = 0
        func place(_ view: NSView, height: CGFloat, inset: CGFloat = 0) {
            let x = Self.gutter + inset
            view.translatesAutoresizingMaskIntoConstraints = true
            view.frame = NSRect(x: x, y: y, width: frame.width - 2 * x, height: height)
            view.autoresizingMask = [.width]
            addSubview(view)
            y += height
        }
        summaryView = model.summary.map { _ in summaryView ?? PopupSummaryView(frame: .zero) }
        if let summaryView { place(summaryView, height: 90) }
        sections = model.sections.map { data in
            let heading = PopupSectionHeading()
            place(heading, height: 30)

            let chart = data.chart.map { _ in HistoryView() }
            if let chart {
                y += 2
                place(chart, height: 70, inset: 1)
                y += 2
            }
            let rows = data.rows.map { _ in
                let row = PopupValueRow()
                place(row, height: 22, inset: 4)
                return row
            }
            return Section(heading: heading, chart: chart, rows: rows)
        }
        setFrameSize(NSSize(width: frame.width, height: y))
    }
}
