import Carbon
import Combine
import Foundation

/// Stats stores modifier virtual key codes (in this order), followed by one physical key.
public struct PopupShortcut: Hashable, Sendable {
    public enum Modifier: UInt16, CaseIterable, Sendable {
        case control = 59, shift = 60, command = 55, option = 58

        var carbon: Int {
            switch self { case .control: controlKey; case .shift: shiftKey; case .command: cmdKey; case .option: optionKey }
        }
    }

    public let keyCode: UInt16
    public let modifiers: Set<Modifier>
    public var codes: [UInt16] { Modifier.allCases.filter(modifiers.contains).map(\.rawValue) + [keyCode] }
    public var carbonModifiers: UInt32 { UInt32(modifiers.reduce(0) { $0 | $1.carbon }) }

    public init?(keyCode: UInt16, modifiers: Set<Modifier>) {
        // Never register a bare key, modifier, Fn, or power button as a global shortcut.
        guard !modifiers.isEmpty, keyCode < 127, !(54...63).contains(keyCode) else { return nil }
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public init?(stored: Any?) {
        guard let array = stored as? [NSNumber], (2...5).contains(array.count),
              array.allSatisfy({ CFGetTypeID($0) == CFNumberGetTypeID() && !CFNumberIsFloatType($0) }),
              let codes = array as? [UInt16], let last = codes.last else { return nil }
        self.init(keyCode: last, modifiers: Set(codes.dropLast().compactMap(Modifier.init(rawValue:))))
        guard self.codes == codes else { return nil }
    }

    public static func key(for metric: Metric) -> String { "\(metric.rawValue)_popup_keyboardShortcut" }
    public static func load(_ metric: Metric, defaults: UserDefaults = .standard) -> Self? {
        Self(stored: defaults.object(forKey: key(for: metric)))
    }

    @MainActor
    public var systemConflict: String? {
        var entries: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&entries) == noErr,
              let list = entries?.takeRetainedValue() as? [[String: Any]] else {
            return "Couldn’t check macOS keyboard shortcuts. Try again."
        }
        let reserved = list.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true &&
            $0[kHISymbolicHotKeyCode] as? UInt16 == keyCode &&
            $0[kHISymbolicHotKeyModifiers] as? UInt32 == carbonModifiers
        }
        return reserved ? "macOS uses this shortcut. Choose another." : nil
    }
}

/// Transient registration results are not preferences and must not be backed up.
@MainActor
public final class PopupShortcutStatus: ObservableObject {
    public static let shared = PopupShortcutStatus()
    @Published public var recording: Metric?
    @Published public var failures: [Metric: String] = [:]
}
