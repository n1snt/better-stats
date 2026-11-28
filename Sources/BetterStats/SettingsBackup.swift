import AppKit
import UniformTypeIdentifiers

@MainActor
enum SettingsBackup {
    static func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.propertyList]
        panel.nameFieldStringValue = "Better Stats Settings.plist"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let domain = try appDomain()
            let data = try SettingsArchive.export(UserDefaults.standard.persistentDomain(forName: domain) ?? [:])
            try data.write(to: url, options: .atomic)
        } catch { show(error, operation: "export", recovery: "Check the save location and your saved settings, then try again.") }
    }

    static func importSettings() -> Bool {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.propertyList]
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw SettingsArchive.ArchiveError.format
            }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let archive = try SettingsArchive(file.read(upToCount: SettingsArchive.byteLimit + 1) ?? Data())
            guard confirm("Replace current settings?", action: "Replace", detail: "Your saved Better Stats settings will be replaced by this backup.") else { return false }
            try changeDomain(archive.replacingSettings(in:))
            return true
        } catch {
            show(error, operation: "import", recovery: "Your settings were not changed. Choose a supported Better Stats backup.")
            return false
        }
    }

    static func reset() -> Bool {
        guard confirm("Reset Better Stats settings?", action: "Reset", detail: "Your saved Better Stats settings will return to their defaults. History and Start at Login will not change.") else { return false }
        do {
            try changeDomain(SettingsArchive.reset)
            return true
        } catch {
            show(error, operation: "reset", recovery: "Open the Better Stats app and try again.")
            return false
        }
    }

    private static func appDomain() throws -> String {
        // The file cannot select a defaults domain, even when opened from another bundle (e.g. tests).
        guard Bundle.main.bundleIdentifier == "app.betterstats.monitor" else {
            throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "Settings backups require the Better Stats app bundle."])
        }
        return "app.betterstats.monitor"
    }

    private static func changeDomain(_ change: ([String: Any]) -> [String: Any]) throws {
        let domain = try appDomain(), defaults = UserDefaults.standard
        defaults.setPersistentDomain(change(defaults.persistentDomain(forName: domain) ?? [:]), forName: domain)
    }

    private static func confirm(_ title: String, action: String, detail: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: action).hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }

    private static func show(_ error: Error, operation: String, recovery: String) {
        let alert = NSAlert()
        alert.messageText = "Couldn’t \(operation) settings"
        alert.informativeText = "\(error.localizedDescription)\n\n\(recovery)"
        alert.runModal()
    }
}
