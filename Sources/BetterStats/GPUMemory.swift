import Foundation
import MonitoringCore
import PopupUI

struct GPUMemory {
    let shared, vramUsed, vramFree: Int64?
    init(_ stats: [String: Any]) {
        func bytes(_ key: String) -> Int64? { hardwareCounter(stats[key]).flatMap(Int64.init(exactly:)) }
        shared = bytes("In use system memory")
        vramUsed = bytes("vramUsedBytes")
        vramFree = bytes("vramFreeBytes")
    }

    var rows: [PopupRow] {
        [("Memory in use", shared), ("VRAM in use", vramUsed), ("Free VRAM", vramFree)].compactMap { label, count in
            count.map { PopupRow(label, ByteCountFormatter.string(fromByteCount: $0, countStyle: .memory)) }
        }
    }

    // iogpu.wired_limit_mb is an unsigned MB setting. Zero means automatic, not a zero-byte limit.
    static func wiredLimit() -> Int64? {
        var mb: UInt32 = 0, size = MemoryLayout<UInt32>.size
        guard sysctlbyname("iogpu.wired_limit_mb", &mb, &size, nil, 0) == 0,
              size == MemoryLayout<UInt32>.size, mb > 0 else { return nil }
        return Int64(mb) * 1_048_576
    }
}

struct GPUMemoryHistory {
    private var device: UInt64?
    private var usesVRAM = false
    private var history: PopupHistory?

    mutating func record(_ memory: GPUMemory, device: UInt64, capacity: Int) {
        // If a dedicated VRAM counter is reported, never graph shared/system allocations as VRAM.
        if self.device != device || (!usesVRAM && memory.vramUsed != nil) {
            history = nil
            self.device = device
            usesVRAM = memory.vramUsed != nil
        }
        let bytes = usesVRAM ? memory.vramUsed : memory.shared
        if history == nil, bytes != nil { history = PopupHistory(capacity: capacity) }
        history?.resize(to: capacity)
        history?.append(bytes.map { Double($0) / 1_048_576 })
    }

    var section: PopupSection? { history.map { .init(title: "Memory usage history", chart: $0.chart(unit: " MiB")) } }
}
