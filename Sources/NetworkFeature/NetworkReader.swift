import Foundation
import SystemConfiguration

// The dynamic store retains this context, not the reader. All access is on its serial queue.
private final class ReaderState: @unchecked Sendable {
    var selection: String?
    var interface: NetworkInterface?
    var traffic: NetworkTotalsStore

    init(totalsCacheURL: URL?) throws {
        traffic = try NetworkTotalsStore(file: totalsCacheURL)
    }

    func refresh(_ store: SCDynamicStore, keys: [String] = []) {
        let name = selection ?? NetworkInterface.primary(in: store)
        let new = name.flatMap { name -> NetworkInterface? in
            let link = SCDynamicStoreCopyValue(store, "State:/Network/Interface/\(name)/Link" as CFString) as? [String: Any]
            guard link?["Active"] as? Bool != false else { return nil }
            return NetworkInterface(name)
        }
        if interface != new || new.map({ keys.contains("State:/Network/Interface/\($0.name)/Link") }) == true {
            traffic.invalidate()
        }
        interface = new
    }
}

public final class NetworkReader: @unchecked Sendable {
    private let queue = DispatchQueue(label: "BetterStats.NetworkReader")
    private let state: ReaderState
    private let store: SCDynamicStore

    /// Without a URL the reader keeps totals only in memory.
    public init(totalsCacheURL: URL? = nil) throws {
        state = try ReaderState(totalsCacheURL: totalsCacheURL)
        var context = SCDynamicStoreContext(
            version: 0, info: Unmanaged.passUnretained(state).toOpaque(),
            retain: { UnsafeRawPointer(Unmanaged<ReaderState>.fromOpaque($0).retain().toOpaque()) },
            release: { Unmanaged<ReaderState>.fromOpaque($0).release() }, copyDescription: nil
        )
        guard let store = SCDynamicStoreCreate(nil, "Better Stats Network" as CFString, { store, keys, info in
            guard let info else { return }
            Unmanaged<ReaderState>.fromOpaque(info).takeUnretainedValue().refresh(store, keys: keys as? [String] ?? [])
        }, &context) else { throw NetworkReadError.configurationUnavailable }
        self.store = store
        guard SCDynamicStoreSetNotificationKeys(store, NetworkInterface.globalKeys as CFArray, NetworkInterface.patterns as CFArray),
              SCDynamicStoreSetDispatchQueue(store, queue) else { throw NetworkReadError.configurationUnavailable }
        queue.sync { state.refresh(store) }
    }

    deinit {
        SCDynamicStoreSetDispatchQueue(store, nil)
    }

    /// Pass nil for automatic selection. An unavailable manual interface never falls back to another.
    public func selectInterface(_ name: String?) {
        queue.sync {
            state.selection = name
            state.refresh(store)
        }
    }

    /// Call on sleep/wake or pause/resume. Keep totals but never measure across the gap.
    public func invalidateBaseline() {
        queue.sync { state.traffic.invalidate() }
    }

    public func resetTotals() throws {
        try queue.sync { try state.traffic.reset() }
    }

    /// Call before releasing an opted-in reader (disable, pause or quit).
    public func flushTotals() throws {
        try queue.sync { try state.traffic.flush() }
    }

    public func read() throws -> NetworkSample {
        try queue.sync {
            guard let interface = state.interface else { throw NetworkReadError.interfaceUnavailable }
            let counters: InterfaceCounters
            do { counters = try interface.counters() }
            catch {
                state.traffic.invalidate()
                throw error
            }
            return try state.traffic.record(counters, on: interface.name, at: DispatchTime.now().uptimeNanoseconds)
        }
    }
}
