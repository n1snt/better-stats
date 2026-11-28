import MonitoringCore
import PopupUI

/// A sample from a display-oriented reader. Fractions and byte rates stay numeric for widgets and alerts.
struct ModuleSample: Sendable {
    let metric: Metric
    var text: String? = nil
    var lines: [String] = []
    var fraction: Double? = nil
    var readRate: Double? = nil
    var writeRate: Double? = nil
    var sections: [PopupSection] = []
    var detailsLoaded = false
    var isBatteryPowered: Bool? = nil
    var isCharging: Bool? = nil
    var batteryMinutes: Int? = nil
    var isChargeHeld: Bool? = nil
    var bluetoothDevices: [BluetoothBatterySample] = []
}
