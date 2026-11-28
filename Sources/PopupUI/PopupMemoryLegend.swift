import MonitoringCore

extension PopupSection {
    /// Use the same saved colors even if the summary ring is hidden or the sample is missing.
    func stylingMemoryLegend(_ prefs: PopupPreferences) -> Self {
        guard prefs.metric == .ram, title == "Memory breakdown" else { return self }
        let palette = prefs.breakdownColors + [prefs.remainingColor]
        guard rows.count == palette.count, zip(rows, palette).contains(where: { $0.legendColor != $1 }) else { return self }
        return Self(title: title, rows: zip(rows, palette).map { row, color in
            PopupRow(row.label, row.value, legendColor: color)
        }, visibilityTitle: visibilityTitle)
    }
}
