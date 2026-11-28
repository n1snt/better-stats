import Foundation
import MonitoringCore
import PopupUI

/// diskutil performs the device-specific SMART negotiation. Never hold up other modules waiting for a drive.
final class DiskSMART: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = false
    private var last: (id: String, time: TimeInterval, health: DiskHealth?)?
    private var temperatureChoice: String?
    private var temperature = UnitTemperature.celsius

    func section(for volume: DiskVolume, interval: Int, defaults: UserDefaults) -> PopupSection {
        lock.lock()
        defer { lock.unlock() }
        let now = ProcessInfo.processInfo.systemUptime
        if let last, last.id == volume.id, now - last.time < Double(interval) {
            let choice = defaults.string(forKey: "temperature_units") ?? "system"
            if temperatureChoice != choice {
                temperatureChoice = choice
                temperature = PopupUnits(defaults).temperature
            }
            return PopupSection(title: "SMART", rows: last.health?.rows(temperature: temperature) ?? [.init("Drive health unavailable", nil)])
        }
        if !pending {
            pending = true
            DispatchQueue.global(qos: .utility).async { [self] in
                let health = Self.read(volume)
                lock.lock()
                last = (volume.id, ProcessInfo.processInfo.systemUptime, health)
                pending = false
                lock.unlock()
            }
        }
        return .loading(title: "SMART", message: "Reading drive health…")
    }

    private static func read(_ volume: DiskVolume) -> DiskHealth? {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        task.arguments = ["info", "-plist", volume.bsd]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0,
              let info = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              info["DeviceIdentifier"] as? String == volume.bsd,
              info["MountPoint"] as? String == volume.url.path,
              ((try? volume.url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString) ?? volume.url.path) == volume.id
        else { return nil }
        return DiskHealth(info)
    }
}
