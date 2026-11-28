import DiskArbitration
import Foundation

public enum DiskSetting: String {
    case volume = "Disk_disk", removable = "Disk_removable", smart = "Disk_SMART"
    case smartInterval = "Disk_updateSMARTInterval", ataSMART = "Disk_ATASMART", processes = "Disk_processes"
    case text = "Disk_textWidgetValue"
    case base = "Disk_base", unit = "Disk_speedUnit"

    public static let smartIntervals = SampleInterval.allCases.map(\.rawValue) + [300]
}

public struct DiskVolume: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let bsd: String
    public let fileSystem: String?
    public let connection: String?
    public let model: String?
    public let removable: Bool

    public static func discover() -> [Self]? {
        guard let session = DASessionCreate(nil),
              let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeUUIDStringKey],
                                                                options: [.skipHiddenVolumes]) else { return nil }
        return urls.compactMap { url -> Self? in
            guard url.path == "/" || url.deletingLastPathComponent().path == "/Volumes",
                  let disk = DADiskCreateFromVolumePath(nil, session, url as CFURL),
                  let bsd = DADiskGetBSDName(disk),
                  let info = DADiskCopyDescription(disk) as? [String: Any] else { return nil }
            let name = info[kDADiskDescriptionVolumeNameKey as String] as? String ?? url.lastPathComponent
            guard name != "Recovery" else { return nil }
            let uuid = try? url.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
            return Self(id: uuid ?? url.path, name: name, url: url, bsd: String(cString: bsd),
                        fileSystem: info[kDADiskDescriptionVolumeKindKey as String] as? String,
                        connection: info[kDADiskDescriptionDeviceProtocolKey as String] as? String,
                        model: (info[kDADiskDescriptionDeviceModelKey as String] as? String)?
                            .trimmingCharacters(in: .whitespaces),
                        removable: info[kDADiskDescriptionMediaRemovableKey as String] as? Bool == true)
        }.sorted { $0.url.path < $1.url.path }
    }
}
