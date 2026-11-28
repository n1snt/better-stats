import AppKit

@MainActor
final class PopupBody: NSView {
    static let width: CGFloat = 280
    static let gutter: CGFloat = 8
    private static let rowHeight: CGFloat = 22
    override var isFlipped: Bool { true }

    private struct Section {
        let heading: PopupSectionHeading
        let chart: HistoryView?
        let rows: [PopupValueRow]
        let loading: PopupLoadingView?
    }
    private var sections: [Section] = []
    private var summaryView: PopupSummaryView?
    private var processIcons: [Int32: NSImage?] = [:]
    var loadIcon: (Int32) -> NSImage? = { NSRunningApplication(processIdentifier: $0)?.icon }
    var loadingAnimationsEnabled = false {
        didSet {
            guard oldValue != loadingAnimationsEnabled else { return }
            for section in sections { section.loading?.setAnimating(loadingAnimationsEnabled) }
        }
    }

    /// Reuse controls for changing values and labels, including reordered process lists.
    func update(_ model: PopupModel) {
        var identitiesChanged = false
        let sectionsChanged = sections.count != model.sections.count || zip(sections, model.sections).contains {
            $0.rows.count != $1.rows.count || ($0.chart == nil) != ($1.chart == nil)
                || $0.loading?.reservedRows != $1.loadingState?.reservedRows
        }
        if sectionsChanged || (summaryView == nil) != (model.summary == nil) {
            rebuild(model)
            identitiesChanged = !processIcons.isEmpty
        }
        if let summary = model.summary { summaryView?.update(summary) }
        for (section, data) in zip(sections, model.sections) {
            section.heading.update(data.title)
            if let loading = data.loadingState { section.loading?.update(message: loading.message) }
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
        for section in sections { section.loading?.setAnimating(false) }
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
        sections = model.sections.enumerated().map { index, data in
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
                place(row, height: Self.rowHeight, inset: 4)
                return row
            }
            let loading = data.loadingState.map { state in
                let existing = sections.indices.contains(index) ? sections[index].loading : nil
                let view = existing ?? PopupLoadingView()
                view.reservedRows = state.reservedRows
                place(view, height: Self.rowHeight * CGFloat(state.reservedRows), inset: 4)
                view.setAnimating(loadingAnimationsEnabled)
                return view
            }
            return Section(heading: heading, chart: chart, rows: rows, loading: loading)
        }
        setFrameSize(NSSize(width: frame.width, height: y))
    }
}
