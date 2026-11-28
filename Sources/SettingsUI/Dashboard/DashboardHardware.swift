import Foundation

struct DashboardHardware: Sendable {
    var productName: String?
    var model: String?
    var osVersion: OperatingSystemVersion?
    var processor: String?
    var physicalCores: Int?
    var threads: Int?
    var efficiencyCores: Int?
    var performanceCores: Int?
    var memoryBytes: Int64?
    var graphics: [Graphics] = []
    var disks: [Disk] = []
    var uptime: TimeInterval?

    struct Graphics: Sendable {
        let name: String
        let cores: Int?

        var description: String { cores.map { "\(name) (\($0) cores)" } ?? name }
    }

    struct Disk: Sendable {
        let name: String
        let bytes: Int64?

        var description: String {
            guard let bytes, bytes > 0 else { return name }
            return "\(name) (\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)))"
        }
    }

    var title: String {
        if let productName { return productName }
        guard let model else { return "Mac" }
        // Older Intel machines don't publish the product node. Use the family, not a guessed year.
        let families = ["MacBookPro": "MacBook Pro", "MacBookAir": "MacBook Air", "MacBook": "MacBook",
                        "Macmini": "Mac mini", "MacPro": "Mac Pro", "iMacPro": "iMac Pro", "iMac": "iMac"]
        let family = model.prefix { $0.isLetter }
        return families[String(family)] ?? model
    }

    var modelYear: String? {
        guard let name = productName,
              let range = name.range(of: #"\b(?:19|20)\d{2}\b"#, options: .regularExpression) else { return nil }
        return String(name[range])
    }

    var osDescription: String? {
        guard let v = osVersion else { return nil }
        let releases = [12: "Monterey", 13: "Ventura", 14: "Sonoma", 15: "Sequoia", 26: "Tahoe", 27: "Golden Gate"]
        let version = "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion == 0 ? "" : ".\(v.patchVersion)")
        return releases[v.majorVersion].map { "macOS \($0) (\(version))" } ?? "macOS \(version)"
    }

    var processorDescription: String? {
        let counts = [physicalCores.map { "\($0) cores" }, threads.map { "\($0) threads" }].compactMap { $0 }
        let lines = [processor, counts.isEmpty ? nil : counts.joined(separator: ", "),
                     efficiencyCores.map { "\($0) efficiency cores" },
                     performanceCores.map { "\($0) performance cores" }].compactMap { $0 }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    var memoryDescription: String? {
        guard let memoryBytes, memoryBytes > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        formatter.allowedUnits = .useGB
        return formatter.string(fromByteCount: memoryBytes)
    }

    var uptimeDescription: String? {
        guard let uptime, uptime.isFinite, uptime >= 0 else { return nil }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = uptime < 60 ? [.second] : [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        formatter.unitsStyle = .full
        return formatter.string(from: uptime)
    }
}
