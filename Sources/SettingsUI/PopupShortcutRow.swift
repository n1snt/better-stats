import Carbon
import MonitoringCore
import SwiftUI

struct PopupShortcutRow: View {
    let module: Metric
    @ObservedObject private var status = PopupShortcutStatus.shared
    @State private var shortcut: PopupShortcut?
    @State private var message: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SettingsRow(title: "Keyboard shortcut") {
                if monitor != nil {
                    Button("Cancel", action: endRecording)
                } else {
                    let label = shortcut?.label
                    Button(label ?? "Record…", action: startRecording)
                        .accessibilityLabel("Record \(module.rawValue) popup shortcut")
                        .accessibilityValue(label ?? "Not set")
                    if shortcut != nil { Button("Clear") { save(nil) } }
                }
            }
            if let hint = message ?? status.failures[module] ?? (monitor != nil
                ? "Press a key with a modifier. If macOS takes the shortcut, try another. Esc cancels." : nil) {
                Text(hint).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { shortcut = PopupShortcut.load(module) }
        .onReceive(NotificationCenter.default.publisher(for: .modulePreferencesChanged)) { _ in
            shortcut = PopupShortcut.load(module)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in endRecording() }
        .onDisappear(perform: endRecording)
    }

    private func startRecording() {
        guard monitor == nil, let window = NSApp.keyWindow else { return }
        status.recording = module // Let the recorder receive even shortcuts already assigned to another module.
        message = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
            guard let window, window.isKeyWindow, event.window === window else { return event }
            if !event.isARepeat { capture(event) }
            return nil
        }
    }

    private func endRecording() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        message = nil
        if status.recording == module { status.recording = nil }
    }

    private func capture(_ event: NSEvent) {
        var modifiers = Set<PopupShortcut.Modifier>()
        if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
        if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
        if event.keyCode == kVK_Escape, modifiers.isEmpty { endRecording(); return }
        guard let chosen = PopupShortcut(keyCode: event.keyCode, modifiers: modifiers) else {
            message = "Include Control, Option, Shift or Command."
            return
        }
        if let other = Metric.allCases.first(where: { $0 != module && PopupShortcut.load($0) == chosen }) {
            message = "\(other.rawValue) uses this shortcut. Choose another."
            return
        }
        if let conflict = chosen.systemConflict { message = conflict; return }
        save(chosen)
    }

    private func save(_ value: PopupShortcut?) {
        UserDefaults.standard.set(value?.codes, forKey: PopupShortcut.key(for: module))
        shortcut = value
        endRecording()
        NotificationCenter.default.post(name: .modulePreferencesChanged, object: module)
    }
}

@MainActor private extension PopupShortcut {
    var label: String {
        let glyphs: [(Modifier, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return glyphs.filter { modifiers.contains($0.0) }.map(\.1).joined() + keyName
    }

    var keyName: String {
        switch Int(keyCode) {
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Space: return "Space"
        case kVK_Delete: return "⌫"
        case kVK_Escape: return "Esc"
        case kVK_ForwardDelete: return "⌦"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        default: break
        }
        let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                     kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        if let index = fKeys.firstIndex(of: Int(keyCode)) { return "F\(index + 1)" }
        let fallback = "Key \(keyCode)"
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return fallback }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            var dead: UInt32 = 0, count = 0, text = [UniChar](repeating: 0, count: 8)
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress,
                  UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                 UInt32(kUCKeyTranslateNoDeadKeysMask), &dead, text.count, &count, &text) == noErr,
                  count > 0 else { return fallback }
            let name = String(decoding: text.prefix(count), as: UTF16.self)
            return name.rangeOfCharacter(from: .controlCharacters) == nil ? name.uppercased() : fallback
        }
    }
}
