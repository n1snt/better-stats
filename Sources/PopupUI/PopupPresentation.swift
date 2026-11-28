import MonitoringCore

extension PopupModel {
    func applying(_ prefs: PopupPreferences) -> Self {
        var sections = sections
        for i in sections.indices where sections[i].chart != nil {
            sections[i].chart?.apply(prefs)
        }
        if prefs.metric == .ram, let i = sections.firstIndex(where: { $0.visibilityTitle == "Memory breakdown" }) {
            sections[i] = sections[i].stylingMemoryLegend(prefs)
        }
        if prefs.reverseOrder, let first = sections.firstIndex(where: { $0.chart?.secondary == false }),
           let second = sections.firstIndex(where: { $0.chart?.secondary == true }) {
            sections.swapAt(first, second)
        }
        var summary = summary
        if var styled = summary, !prefs.breakdownColors.isEmpty {
            if styled.segments.count == prefs.breakdownColors.count {
                styled.segments = zip(styled.segments, prefs.breakdownColors).map { .init($0.fraction, $1) }
            }
            styled.remainingColor = prefs.remainingColor
            summary = styled
        }
        return Self(sections: sections, summary: summary)
    }
}
