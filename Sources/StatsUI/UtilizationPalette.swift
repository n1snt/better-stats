import AppKit

/// Muted inks on light surfaces, pastel tints on dark ones. AppKit resolves
/// these at draw time so the menu can follow its own appearance, not the app's.
@MainActor enum UtilizationPalette {
    static let low = adaptive(light: 0x304D65, dark: 0xBAD9EA)
    static let medium = adaptive(light: 0x68462C, dark: 0xF3D2AD)
    static let high = adaptive(light: 0x754353, dark: 0xF1BFCB)

    private static func adaptive(light: Int, dark: Int) -> NSColor {
        func sRGB(_ rgb: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(rgb >> 16) / 255,
                    green: CGFloat((rgb >> 8) & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        let ink = sRGB(light), pastel = sRGB(dark)
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? pastel : ink
        }
    }
}
