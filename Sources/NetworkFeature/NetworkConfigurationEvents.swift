import Foundation
@preconcurrency import SystemConfiguration

extension NetworkConfiguration {
    /// Only watched while the connection details are on screen. Coalesce a burst of DHCP/Wi-Fi changes.
    public static func changes() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { output in
            let state = ChangeSink(output)
            var context = SCDynamicStoreContext(
                version: 0, info: Unmanaged.passUnretained(state).toOpaque(),
                retain: { UnsafeRawPointer(Unmanaged<ChangeSink>.fromOpaque($0).retain().toOpaque()) },
                release: { Unmanaged<ChangeSink>.fromOpaque($0).release() }, copyDescription: nil)
            guard let store = SCDynamicStoreCreate(nil, "Better Stats popup details" as CFString, { _, _, info in
                if let info { Unmanaged<ChangeSink>.fromOpaque(info).takeUnretainedValue().output.yield(()) }
            }, &context),
                  SCDynamicStoreSetNotificationKeys(store, NetworkInterface.globalKeys as CFArray,
                      ["State:/Network/(Interface|Service)/[^/]+/(IPv4|IPv6|DNS|AirPort|Link)"] as CFArray),
                  SCDynamicStoreSetDispatchQueue(store, DispatchQueue(label: "BetterStats.NetworkChanges", qos: .utility))
            else { output.yield(()); output.finish(); return }
            output.onTermination = { _ in SCDynamicStoreSetDispatchQueue(store, nil) }
            output.yield(())
        }
    }
}

private final class ChangeSink: Sendable {
    let output: AsyncStream<Void>.Continuation
    init(_ output: AsyncStream<Void>.Continuation) { self.output = output }
}
