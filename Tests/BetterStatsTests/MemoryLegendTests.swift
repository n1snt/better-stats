import Darwin
import Testing
@testable import BetterStats
@testable import RAMFeature

// The RAM popup in Stats shows app/wired/compressed shares plus the unfilled
// (free) share. 16 pages split 4/3/2/7 give distinct sizes for all four labels.
@Test func ramLegendDescribesRingAndRetainsUnknownSwap() throws {
    var vm = vm_statistics64()
    vm.active_count = 4
    vm.wire_count = 3
    vm.compressor_page_count = 2
    let memory = try RAMSample(total: 65536, pageSize: 4096, vm: vm, swap: nil, pressure: nil, memoryLevel: nil)
    let sections = ramSections(memory, history: .init(capacity: 1))
    let rows = try #require(sections.first { $0.title == "Memory breakdown" }).rows
    #expect(rows.map(\.label) == ["App", "Wired", "Compressed", "Free"])
    #expect(rows.map(\.legendColor) == [.blue, .orange, .pink, .gray])
    #expect(rows.prefix(3).map(\.legendColor) == ramSummary(memory).segments.map(\.color))
    #expect(Set(rows.compactMap(\.value)).count == 4)
    let swap = try #require(sections.first { $0.title == "Swap" }).rows
    #expect(swap.prefix(3).allSatisfy { $0.value == nil })
}
