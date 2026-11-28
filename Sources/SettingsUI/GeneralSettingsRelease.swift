import Foundation

/// Only an official Better Stats release can produce a link for the Open Release button.
public struct GeneralSettingsRelease: Equatable, Sendable, Decodable {
    public let tag: String
    public let url: URL

    private enum CodingKeys: String, CodingKey {
        case tag = "tag_name", url = "html_url"
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        tag = try fields.decode(String.self, forKey: .tag)
        let link = try fields.decode(String.self, forKey: .url)
        guard Self.version(tag) != nil, link == "https://github.com/n1snt/better-stats/releases/tag/\(tag)",
              let url = URL(string: link) else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: fields, debugDescription: "Unrecognized release.")
        }
        self.url = url
    }

    public func compared(to installed: String?) -> ReleaseStatus {
        guard let installed, let local = Self.version(installed), let remote = Self.version(tag) else { return .failed }
        return local.lexicographicallyPrecedes(remote) ? .available(self) : .current
    }

    public static func status(code: Int, data: Data, installed: String?) -> ReleaseStatus {
        if code == 404 { return .noRelease }
        guard code == 200, let release = try? JSONDecoder().decode(Self.self, from: data) else { return .failed }
        return release.compared(to: installed)
    }

    // The app publishes numeric bundle versions and matching tags (e.g. 1.0.1 / v1.0.1).
    private static func version(_ string: String) -> [UInt]? {
        let digits = string.hasPrefix("v") ? string.dropFirst() : string[...]
        let parts = digits.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var numbers = [UInt]()
        for part in parts {
            guard !part.isEmpty, part.utf8.allSatisfy({ (48...57).contains($0) }), let n = UInt(part) else { return nil }
            numbers.append(n)
        }
        return numbers + Array(repeating: 0, count: 3 - numbers.count)
    }
}
