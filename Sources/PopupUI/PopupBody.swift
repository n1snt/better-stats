import AppKit
import SwiftUI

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
        let month: ClockPopupCalendar?
        let clocks: [NSHostingView<ClockPopupRow>]
    }
    private var sections: [Section] = []
    private var model: PopupModel?
    private var ranking = PopupProcessRanking()
    private var summaryView: PopupSummaryView?
    private struct ProcessKey: Hashable {
        let pid: Int32
        let start: ProcessStart?
    }
    private var processIcons: [ProcessKey: NSImage?] = [:]
    var loadIcon: (Int32) -> NSImage? = { NSRunningApplication(processIdentifier: $0)?.icon }
    var loadingAnimationsEnabled = false {
        didSet {
            guard oldValue != loadingAnimationsEnabled else { return }
            for section in sections { section.loading?.setAnimating(loadingAnimationsEnabled) }
        }
    }

    /// Reuse controls for changing values and labels, including reordered process lists.
    func update(_ model: PopupModel) {
        self.model = model
        if !model.sections.contains(where: { $0.title == "Top processes" }) { ranking = PopupProcessRanking() }
        var identitiesChanged = false
        let sectionsChanged = sections.count != model.sections.count || zip(sections, model.sections).contains {
            $0.rows.count != $1.rows.count || ($0.chart == nil) != ($1.chart == nil)
                || $0.loading?.reservedRows != $1.loadingState?.reservedRows
                || ($0.month == nil) != ($1.month == nil) || $0.clocks.count != $1.clocks.count
        }
        if sectionsChanged || (summaryView == nil) != (model.summary == nil) {
            rebuild(model)
            identitiesChanged = !processIcons.isEmpty
        }
        if let summary = model.summary { summaryView?.update(summary) }
        for (section, data) in zip(sections, model.sections) {
            section.heading.update(data.title)
            if let month = data.month { section.month?.update(month) }
            for (view, clock) in zip(section.clocks, data.clocks) where view.rootView.clock != clock {
                view.rootView = ClockPopupRow(clock: clock)
            }
            if let loading = data.loadingState { section.loading?.update(message: loading.message) }
            if let chart = data.chart { section.chart?.update(chart, title: data.title) }
            let top = data.title == "Top processes"
            let rows = top ? ranking.display(data.rows) : data.rows
            for (index, pair) in zip(section.rows, rows).enumerated() {
                let (view, row) = pair
                if view.processID != row.processID || view.processStart != row.processStart { identitiesChanged = true }
                view.update(row, locked: top && ranking.locked(index))
                if top && row.processStart != nil && view.toggleLock == nil {
                    view.toggleLock = { [weak self, weak view] selected in
                        guard let self, let model = self.model, view?.processID == selected.processID,
                              view?.processStart == selected.processStart else { return }
                        ranking.toggle(index, row: selected)
                        update(model)
                    }
                }
            }
        }
        if identitiesChanged {
            var current: [ProcessKey: NSImage?] = [:]
            for section in sections {
                for row in section.rows {
                    guard let id = row.processID else { continue }
                    let key = ProcessKey(pid: id, start: row.processStart)
                    let icon = current[key] ?? processIcons[key] ?? loadIcon(id)
                    current.updateValue(icon, forKey: key) // Cache missing daemon icons too.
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
            let month = data.month.map { snapshot in
                let view = sections.lazy.compactMap(\.month).first ?? ClockPopupCalendar(snapshot)
                place(view, height: 178)
                return view
            }
            if month == nil { place(heading, height: 30) }
            let clocks = data.clocks.map { clock in
                let view = NSHostingView(rootView: ClockPopupRow(clock: clock))
                place(view, height: 44, inset: 4)
                return view
            }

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
            return Section(heading: heading, chart: chart, rows: rows, loading: loading, month: month, clocks: clocks)
        }
        setFrameSize(NSSize(width: frame.width, height: y))
    }
}
