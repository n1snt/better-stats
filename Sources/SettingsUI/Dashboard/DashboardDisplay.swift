import AppKit

struct DashboardDisplay {
    let name: String
    let sizeMM: CGSize?
    let pixelWidth: Int?
    let pixelHeight: Int?
    let refreshRate: Double?

    @MainActor
    static func current() -> [Self] {
        NSScreen.screens.map { screen in
            let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            let mode = id.flatMap { CGDisplayCopyDisplayMode($0) }
            return Self(name: screen.localizedName, sizeMM: id.map(CGDisplayScreenSize),
                        pixelWidth: mode?.pixelWidth ?? id.map(CGDisplayPixelsWide),
                        pixelHeight: mode?.pixelHeight ?? id.map(CGDisplayPixelsHigh),
                        refreshRate: mode?.refreshRate)
        }
    }

    var description: String {
        var title = name.isEmpty ? "Display" : name
        if let sizeMM, sizeMM.width > 0, sizeMM.height > 0 {
            let inches = hypot(Double(sizeMM.width), Double(sizeMM.height)) / 25.4
            if inches.isFinite { title += " (\(inches.formatted(.number.precision(.fractionLength(0...1))))″)" }
        }
        var details: [String] = []
        if let pixelWidth, let pixelHeight, pixelWidth > 0, pixelHeight > 0 {
            details.append("\(pixelWidth) × \(pixelHeight)")
        }
        if let refreshRate, refreshRate.isFinite, refreshRate > 0 {
            details.append("\(refreshRate.formatted(.number.precision(.fractionLength(0...2)))) Hz")
        }
        return details.isEmpty ? title : "\(title)\n\(details.joined(separator: ", "))"
    }
}
