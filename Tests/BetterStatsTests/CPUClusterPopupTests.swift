import Testing
@testable import BetterStats
@testable import CPUFeature

// Stats' CPU/popup.swift shows a row for each installed cluster class, even if that
// class has no current operating frequency. Synthetic ticks stand in for E/S cores.
@Test func frequencySectionShowsOnlyInstalledClustersAndKeepsMissingMeasurements() throws {
    let tick = CoreTicks(user: 1, system: 1, idle: 5, nice: 0)
    let zero = CoreTicks(user: 0, system: 0, idle: 0, nice: 0)
    let cpu = try CPUSample.measure(previous: [zero, zero], current: [tick, tick],
                                    clusters: [0: .efficiency, 1: .super], physicalCount: 2, averages: nil)
    let read = CPUFrequencySample(valueMHz: nil, eCoreMHz: 834, pCoreMHz: nil, sCoreMHz: nil)
    let sections = cpuSections(cpu, history: .init(capacity: 1), units: .init(), frequency: .measured(read))
    let frequency = try #require(sections.first { $0.title == "Frequency" })
    #expect(frequency.rows.map(\.label) == ["Efficiency cores", "Super cores"])
    #expect(frequency.rows.map(\.value) == ["834 MHz", nil])
    #expect(CPUDetails.Frequency.collecting.text(for: .efficiency) == "Loading…")
}
