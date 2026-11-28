import Foundation
import MonitoringCore
import XCTest

final class MonitorPreferencesTests: XCTestCase {
    @MainActor
    func testFreshInstallDefaultsAndSavedOverrides() throws {
        let name = "tests.betterstats.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = MonitorPreferences(defaults: defaults)
        XCTAssertTrue(preferences.combinedModules)
        XCTAssertTrue(CombinedPreferences(defaults).summary)
        XCTAssertEqual(CombinedPreferences(defaults).modifier, .option)
        preferences.combinedModules = false
        XCTAssertEqual(Metric.allCases.filter { preferences.isEnabled($0) }, [.cpu, .ram, .network])
        for metric in [Metric.cpu, .gpu, .ram, .sensors, .network, .clock] {
            XCTAssertEqual(preferences.interval(for: metric), .two)
        }
        XCTAssertEqual(preferences.processInterval(for: .cpu), .two)
        XCTAssertEqual(preferences.interval(for: .disk), .ten)
        XCTAssertEqual(preferences.interval(for: .battery), .fifteen)
        XCTAssertEqual(preferences.interval(for: .bluetooth), .fifteen)
        XCTAssertEqual(Metric.allCases, [.cpu, .gpu, .ram, .disk, .sensors, .network, .battery, .bluetooth, .clock])
        XCTAssertEqual(preferences.selectedSensor, "Average System Total")
        preferences.setInterval(.one, for: .cpu)
        preferences.setProcessInterval(.one, for: .cpu)
        preferences.setEnabled(true, for: .sensors)
        preferences.paused = true
        let restored = MonitorPreferences(defaults: defaults)
        XCTAssertFalse(restored.combinedModules)
        XCTAssertEqual(restored.interval(for: .cpu), .one)
        XCTAssertEqual(restored.processInterval(for: .cpu), .one)
        XCTAssertTrue(restored.isEnabled(.sensors))
        XCTAssertTrue(restored.paused)
    }
}
