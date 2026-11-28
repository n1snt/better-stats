import Testing
@testable import BetterStats

@Test func changingPopupHistorySizePreservesNewestSamplesInOrder() {
    var history = PopupHistory(capacity: 3)
    for rate in [1.0, 2, 3, 4] {
        history.record(.module(ModuleSample(metric: .disk, readRate: rate, writeRate: 10 * rate)))
    }
    history.resize(to: 2)
    #expect(history.chart(unit: "B/s").samples == [3, 4])
    history.resize(to: 5)
    history.gap()
    #expect(history.chart(unit: "B/s", second: true).samples == [30, 40, nil])
}
