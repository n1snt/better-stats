import Foundation
import MonitoringCore
import XCTest
@testable import BetterStats

final class BluetoothModuleTests: XCTestCase {
    typealias Device = BluetoothDeviceSample

    // Bluetooth SIG Battery Service 0x180F, Battery Level characteristic 0x2A19:
    // UInt8 percentage, no sentinel/fallback value. No radio or permissions needed.
    func testGATTLevelParserRejectsMalformedReadings() {
        XCTAssertEqual(BluetoothLEWorker.batteryFraction(Data([0])), 0)
        XCTAssertEqual(BluetoothLEWorker.batteryFraction(Data([73])), 0.73)
        XCTAssertEqual(BluetoothLEWorker.batteryFraction(Data([100])), 1)
        for invalid in [nil, Data(), Data([101]), Data([255]), Data([50, 0])] {
            XCTAssertNil(BluetoothLEWorker.batteryFraction(invalid))
        }
    }

    func testSavedLEPreferenceDoesNotAuthorizeAnotherRun() {
        let first = BluetoothLE.Activation()
        XCTAssertFalse(first.active)
        first.active = true
        XCTAssertTrue(first.active)
        XCTAssertFalse(BluetoothLE.Activation().active)
    }

    func testGATTChooserAndAlertsUseStableUUIDNotDisplayName() {
        let domain = UUID().uuidString, defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let uuid = "67AA8DD1-EEEF-45E8-B293-32F0ABBA59F0"
        var passive = [Device(id: "AA:AB:CC:DD:EE:FF", name: "Keyboard")]
        let gatt = Device(id: uuid, name: "Keyboard", levels: ["Battery": 0.3])
        Device.mergeLE([gatt], into: &passive)
        Device.mergeLE([gatt], into: &passive)
        XCTAssertEqual(passive.count, 2)
        XCTAssertEqual(passive.last?.name, "Keyboard (LE)")
        defaults.set(true, forKey: "ble_" + uuid.lowercased())
        let sample = Device.sample(passive, details: false, defaults: defaults)
        XCTAssertEqual(sample.fraction, 0.3)
        XCTAssertEqual(sample.bluetoothDevices.last?.id, uuid.lowercased())
        XCTAssertNil(sample.bluetoothDevices.first?.fraction)
        XCTAssertEqual(BatteryPreferences.validates(key: BluetoothLE.enabledKey, value: 1), false)
        XCTAssertEqual(BatteryPreferences.validates(key: BluetoothLE.enabledKey, value: true), true)
    }

    // Ported from Stats/Tests/Bluetooth.swift at d57b39d. A USB-charging keyboard
    // can have a different powerd name but the same HID/Bluetooth address.
    func testChargingKeyboardAndAddressPriority() {
        let first = Device(id: "90-9c-4a-b4-19-38", name: "Keyboard")
        let second = Device(id: "90-9c-4a-b4-19-39", name: "Keyboard")
        let accessory = Device(id: "usb-keyboard", name: "Magic Keyboard with Touch ID")
        let hid = Device(id: first.id, name: accessory.name)
        XCTAssertEqual(accessory.match([first, second], hid: [hid], excluding: []), 0)
        XCTAssertEqual(Device(id: "90:9C:4A:B4:19:39", name: "Keyboard").match([first, second], hid: [], excluding: []), 1)
        XCTAssertNil(first.match([first], hid: [], excluding: [first.id]))
    }

    func testAmbiguousHIDNamesAndProductIDsNeverMergeKeyboards() {
        let first = Device(id: "first", name: "First keyboard", vendor: 1452, product: 666)
        let second = Device(id: "second", name: "Second keyboard", vendor: 1452, product: 666)
        let accessory = Device(id: "usb-keyboard", name: "Magic Keyboard", vendor: 1452, product: 666)
        let hid = [Device(id: first.id, name: accessory.name), Device(id: second.id, name: accessory.name)]
        XCTAssertNil(accessory.match([first, second], hid: hid, excluding: []))
        XCTAssertNil(accessory.match([first], hid: hid, excluding: []))
        XCTAssertEqual(accessory.match([first], hid: [], excluding: []), 0)
        XCTAssertNil(accessory.match([first, second], hid: [], excluding: []))
        XCTAssertNil(Device(id: "other", name: "Second keyboard").match([first], hid: [], excluding: []))
    }

    // Field names from Stats/Bluetooth/readers.swift :: fetchPmsetAccessoryLevels.
    func testCombinedPartsMissingValuesAndSelectionIndependentAlerts() {
        let parsed = BluetoothAccessoryLevels.parse([
            ["Accessory Identifier": "pods", "Name": "Earbuds", "Group Identifier": "group",
             "Part Identifier": "Combined", "Current Capacity": 46,
             "Combined Parts": [["Part Identifier": "left", "Current Capacity": 20],
                                ["Part Identifier": "right", "Current Capacity": -1]]],
            ["Accessory Identifier": "case", "Name": "Earbuds Case", "Group Identifier": "group",
             "Part Identifier": "Case", "Current Capacity": 70]
        ])
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed.first?.levels, ["Left": 0.2, "Case": 0.7])
        let domain = UUID().uuidString, defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        var sample = Device.sample(parsed, details: false, defaults: defaults)
        XCTAssertNil(sample.fraction)
        XCTAssertEqual(sample.bluetoothDevices, [.init(id: "pods", name: "Earbuds", fraction: 0.2)])
        XCTAssertTrue(sample.sections.isEmpty)
        defaults.set(true, forKey: "ble_pods")
        sample = Device.sample(parsed, details: true, defaults: defaults)
        XCTAssertEqual(sample.fraction, 0.2)
        XCTAssertEqual(sample.lines.count, 2)
        XCTAssertEqual(sample.sections.map(\.visibilityTitle), ["Devices"])
        XCTAssertEqual(sample.sections.first?.rows.map(\.label), ["Case", "Left"])
    }

    @MainActor func testDeviceReplacementAtSameCount() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        for ids in [["bluetooth", "mouse"], ["usb", "mouse"], ["bluetooth", "mouse"], ["mouse"], [], ["usb"]] {
            let devices = ids.map { Device(id: $0, name: $0) }
            let sample = Device.sample(devices, details: true, defaults: defaults)
            let inventory = MonitoringCore.BluetoothInventory.shared
            inventory.replace(devices.map(\.identity))
            XCTAssertEqual(inventory.devices.map(\.id), ids)
            XCTAssertEqual(sample.bluetoothDevices.map(\.id), ids)
            XCTAssertEqual(sample.sections.map(\.title), ids.isEmpty ? ["Devices"] : ids)
            XCTAssertFalse(sample.sections.contains(where: \.isLoading))
        }
        MonitoringCore.BluetoothInventory.shared.replace([])
    }
}
