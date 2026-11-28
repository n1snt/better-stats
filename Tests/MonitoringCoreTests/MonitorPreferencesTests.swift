import Foundation
import MonitoringCore
import XCTest

final class MonitorPreferencesTests: XCTestCase {
    @MainActor
    func testFreshInstallAndSavedSettingsMatchReference() throws {
        let name = "tests.betterstats.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = MonitorPreferences(defaults: defaults)
        XCTAssertEqual(Metric.allCases.filter { preferences.isEnabled($0) }, [.cpu, .ram, .network])
        XCTAssertEqual(preferences.interval(for: .cpu), .one)
        XCTAssertEqual(preferences.interval(for: .disk), .ten)
        XCTAssertEqual(Metric.allCases, [.cpu, .gpu, .ram, .disk, .sensors, .network, .battery, .bluetooth, .clock])
        XCTAssertEqual(preferences.selectedSensor, "Average System Total")
        preferences.setInterval(.two, for: .cpu)
        preferences.setEnabled(true, for: .sensors)
        preferences.paused = true
        let restored = MonitorPreferences(defaults: defaults)
        XCTAssertEqual(restored.interval(for: .cpu), .two)
        XCTAssertTrue(restored.isEnabled(.sensors))
        XCTAssertTrue(restored.paused)
    }
}
