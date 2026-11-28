import Carbon
import Combine
import MonitoringCore

@MainActor
final class PopupHotKeys {
    private struct Registration {
        let shortcut: PopupShortcut
        let id: UInt32
        let ref: EventHotKeyRef
    }

    static let signature: OSType = 0x4253504B // BSPK
    private let open: (Metric) -> Void
    private let defaults: UserDefaults
    private var enabled = Set<Metric>()
    private var active: [Metric: Registration] = [:]
    private var nextID: UInt32 = 0
    private var handler: EventHandlerRef?
    private var captureChanges: AnyCancellable?

    init(defaults: UserDefaults = .standard, open: @escaping (Metric) -> Void) {
        self.open = open
        self.defaults = defaults
        captureChanges = PopupShortcutStatus.shared.$recording.dropFirst().sink { [weak self] metric in
            self?.update(capturing: metric != nil)
        }
    }

    func configure(enabled: Set<Metric>) {
        self.enabled = enabled
        update(capturing: PopupShortcutStatus.shared.recording != nil)
    }

    func stop() { configure(enabled: []) }

    private func update(capturing: Bool) {
        let desired = Dictionary(uniqueKeysWithValues: (capturing ? [] : enabled).compactMap { metric in
            PopupShortcut.load(metric, defaults: defaults).map { (metric, $0) }
        })
        for (metric, registration) in active where desired[metric] != registration.shortcut {
            UnregisterEventHotKey(registration.ref)
            active.removeValue(forKey: metric)
        }
        var failures: [Metric: String] = [:]
        for metric in Metric.allCases where active[metric] == nil {
            guard let shortcut = desired[metric] else { continue }
            if let conflict = shortcut.systemConflict {
                failures[metric] = conflict
                continue
            }
            if let other = active.first(where: { $0.value.shortcut == shortcut }) {
                failures[metric] = "\(other.key.rawValue) uses this shortcut."
                continue
            }
            guard installHandler() else {
                failures[metric] = "Couldn’t start keyboard shortcuts."
                continue
            }
            nextID &+= 1
            let id = EventHotKeyID(signature: Self.signature, id: nextID)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers, id,
                                             GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
            if status == noErr, let ref {
                active[metric] = Registration(shortcut: shortcut, id: nextID, ref: ref)
            } else {
                failures[metric] = "This shortcut is unavailable. Choose another."
            }
        }
        if active.isEmpty, let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
        if failures != PopupShortcutStatus.shared.failures { PopupShortcutStatus.shared.failures = failures }
    }

    private func installHandler() -> Bool {
        if handler != nil { return true }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout.size(ofValue: key), nil, &key) == noErr else {
                return OSStatus(eventNotHandledErr)
            }
            let owner = Unmanaged<PopupHotKeys>.fromOpaque(context).takeUnretainedValue()
            return MainActor.assumeIsolated { owner.dispatch(key) }
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
        return result == noErr
    }

    private func dispatch(_ key: EventHotKeyID) -> OSStatus {
        guard key.signature == Self.signature,
              let metric = active.first(where: { $0.value.id == key.id })?.key else { return OSStatus(eventNotHandledErr) }
        open(metric)
        return noErr
    }

    isolated deinit {
        for registration in active.values { UnregisterEventHotKey(registration.ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
