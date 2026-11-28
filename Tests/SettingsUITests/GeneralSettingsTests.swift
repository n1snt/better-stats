import Foundation
import SettingsUI
import XCTest

final class GeneralSettingsTests: XCTestCase {
    // GitHub /releases/latest fields for this repo's tag convention (v1.0.1).
    private func payload(tag: String = "v1.0.1", link: String? = nil) throws -> Data {
        try JSONEncoder().encode(["tag_name": tag,
                                  "html_url": link ?? "https://github.com/n1snt/better-stats/releases/tag/\(tag)"])
    }

    func testCurrentNewerAndUnknownVersions() throws {
        let data = try payload(tag: "v1.10.0")
        func status(_ installed: String?) -> ReleaseStatus {
            GeneralSettingsRelease.status(code: 200, data: data, installed: installed)
        }
        guard case let .available(release) = status("1.2.9") else { return XCTFail("Expected numeric version comparison") }
        XCTAssertEqual(release.url.absoluteString, "https://github.com/n1snt/better-stats/releases/tag/v1.10.0")
        XCTAssertEqual(status("1.10"), .current)
        XCTAssertEqual(status("2.0.0"), .current)
        XCTAssertEqual(status(nil), .failed)
        XCTAssertEqual(status("dev"), .failed)
    }

    func testUntrustedOrUnrecognizedReleaseNeverOpensALink() throws {
        for tag in ["1..2", "v1.0.1-beta", "v1.0.1/../../other", "v1.0.+1", "1.2.3.4", ""] {
            XCTAssertEqual(GeneralSettingsRelease.status(code: 200, data: try payload(tag: tag), installed: "0"), .failed, tag)
        }
        for link in ["https://github.com.evil.invalid/n1snt/better-stats/releases/tag/v1.0.1",
                     "https://github.com/other/better-stats/releases/tag/v1.0.1",
                     "https://github.com/n1snt/better-stats/releases/tag/v1.0.2",
                     "https://github.com/n1snt/better-stats/releases/tag/v1.0.1?redirect=foo",
                     "file:///Applications/Better%20Stats.app"] {
            XCTAssertEqual(GeneralSettingsRelease.status(code: 200, data: try payload(link: link), installed: "0"), .failed, link)
        }
        XCTAssertEqual(GeneralSettingsRelease.status(code: 200, data: Data(), installed: "1"), .failed)
        XCTAssertEqual(GeneralSettingsRelease.status(code: 404, data: Data(), installed: "1"), .noRelease)
        XCTAssertEqual(GeneralSettingsRelease.status(code: 403, data: Data(), installed: "1"), .failed)
    }

    func testAutomaticCheckCadenceAcrossLaunchesAndClockChanges() {
        let now = Date(timeIntervalSinceReferenceDate: 8 * 86_400)
        func delay(_ interval: UpdateInterval, since elapsed: TimeInterval?, launch: Bool = false) -> TimeInterval? {
            interval.delay(lastAttempt: elapsed.map { now.addingTimeInterval(-$0) }, now: now, onLaunch: launch)
        }
        XCTAssertNil(delay(.never, since: nil, launch: true))
        XCTAssertNil(delay(.launch, since: nil))
        XCTAssertEqual(delay(.launch, since: 0, launch: true), 0)
        XCTAssertEqual(delay(.daily, since: nil), 0)
        XCTAssertEqual(delay(.daily, since: 90_000), 0)
        XCTAssertEqual(delay(.daily, since: 1_000, launch: true), 85_400)
        XCTAssertEqual(delay(.weekly, since: 86_400), 6 * 86_400)
        XCTAssertEqual(delay(.daily, since: -50_000), 86_400)
    }
}
