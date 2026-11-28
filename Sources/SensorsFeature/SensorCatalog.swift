/*
 Sensor names and keys adapted from Stats/Modules/Sensors/values.swift (2020).
 MIT License
 Copyright (c) 2019 Serhiy Mytrovtsiy

 Permission is hereby granted, free of charge, to any person obtaining a copy
 of this software and associated documentation files (the "Software"), to deal
 in the Software without restriction, including without limitation the rights
 to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 copies of the Software, and to permit persons to whom the Software is
 furnished to do so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 SOFTWARE.
*/
import Foundation

struct SensorCatalog {
    static let m1CPU = ["Tp09", "Tp0T", "Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b"]
    static let m1GPU = ["Tg05", "Tg0D", "Tg0L", "Tg0T"]

    let cpu: [String]
    let gpu: [String]
    let names: [String: String]

    init(isM1: Bool) {
        var names = [
            "PSTR": "System Total", "PDTR": "DC In", "PMTR": "Memory Total",
            "PC0C": "CPU Core", "PCAM": "CPU Core (IMON)", "PCPC": "CPU Package",
            "PCTR": "CPU Total", "PCPT": "CPU Package total", "PCPR": "CPU Package total (SMC)",
            "PC0R": "CPU Computing high side", "PC0G": "CPU GFX", "PCEC": "CPU VccEDRAM",
            "PCPG": "GPU Intel Graphics", "PG0C": "GPU", "PG0R": "GPU 1", "PG1R": "GPU 2",
            "PCGC": "Intel GPU", "PCGM": "Intel GPU (IMON)", "PC3C": "RAM", "PPBR": "Battery",
            "PU1R": "Thunderbolt Left", "PU2R": "Thunderbolt Right",
            "VCAC": "CPU IA", "VCSC": "CPU System Agent", "VCTC": "GPU Intel Graphics",
            "VG0C": "GPU", "VM0R": "Memory", "Vb0R": "CMOS", "VD0R": "DC In",
            "VP0R": "12V rail", "Vp0C": "12V vcc", "VV2S": "3V", "VR3R": "3.3V",
            "VV1S": "5V", "VV9S": "12V", "VeES": "PCI 12V",
            "IC0R": "CPU High side", "IG0R": "GPU High side", "ID0R": "DC In",
            "IBAC": "Battery", "IDBR": "Brightness", "IU1R": "Thunderbolt Left", "IU2R": "Thunderbolt Right",
            "TaLP": "Airflow left", "TaRF": "Airflow right", "TH0x": "NAND", "TB1T": "Battery 1",
            "TB2T": "Battery 2", "TW0P": "Airport", "TL0P": "Display", "TTLD": "Thunderbolt left",
            "TTRD": "Thunderbolt right", "TN0D": "Northbridge diode", "TN0H": "Northbridge heatsink",
            "TN0P": "Northbridge proximity", "Tm0P": "Mainboard", "TC0D": "CPU diode",
            "TC0E": "CPU diode virtual", "TC0F": "CPU diode filtered", "TC0H": "CPU heatsink",
            "TC0P": "CPU proximity", "TCAD": "CPU package", "TCGC": "GPU Intel Graphics",
            "TG0D": "GPU diode", "TGDD": "GPU AMD Radeon", "TG0H": "GPU heatsink", "TG0P": "GPU proximity",
            "F0Ac": "Left fan", "F1Ac": "Right fan"
        ]
        var cpuKeys: [String] = []
        for i in 0..<10 {
            for (pattern, label) in [("TA%P","Ambient %"), ("TZ%C","Thermal zone %"), ("TC%c","CPU core %"),
                                     ("TC%C","CPU Core %"), ("VC%C","CPU Core %"), ("TI%P","Thunderbolt %"),
                                     ("TH%A","Disk % (A)"), ("TH%B","Disk % (B)"), ("TH%C","Disk % (C)")] {
                let key = pattern.replacingOccurrences(of: "%", with: "\(i)")
                names[key] = label.replacingOccurrences(of: "%", with: "\(i+1)")
                if pattern.hasPrefix("TC") { cpuKeys.append(key) }
            }
        }
        if isM1 {
            names["PDBR"] = "Power Delivery Brightness"
            for (index, key) in Self.m1CPU.enumerated() {
                names[key] = index < 2 ? "CPU efficiency core \(index+1)" : "CPU performance core \(index-1)"
            }
            for (index, key) in Self.m1GPU.enumerated() { names[key] = "GPU \(index+1)" }
            for (index, key) in ["Tm02","Tm06","Tm08","Tm09"].enumerated() { names[key] = "Memory \(index+1)" }
            cpuKeys += Self.m1CPU
        }
        self.names = names
        cpu = cpuKeys
        gpu = isM1 ? Self.m1GPU : []
    }

    func unit(_ key: String) -> SensorUnit? {
        if EnergyReport.keys.contains(key) { return .watts }
        switch key {
        case "Average CPU", "Hottest CPU", "Average GPU", "Hottest GPU": return .celsius
        case SensorsReader.defaultKey: return .watts
        case "Total System Consumption": return .wattHours
        case "Fastest fan": return .rpm
        default: break
        }
        guard key.utf8.count == 4, key.utf8.allSatisfy({ (32...126).contains($0) }) else { return nil }
        switch key.first {
        case "F" where key.hasSuffix("Ac") && key.utf8.dropFirst().first.map({ (48...57).contains($0) }) == true: return .rpm
        case "T": return .celsius
        case "V": return .volts
        case "P": return .watts
        case "I": return .amperes
        default: return nil
        }
    }

    func validated(_ value: Double?, key: String, unit: SensorUnit) -> Double? {
        guard let value, value.isFinite else { return nil }
        switch unit {
        case .celsius: return (cpu.contains(key) ? (10.0...120).contains(value) : value > 0 && value <= 110) ? value : nil
        case .amperes: return (0..<100).contains(value) ? (key == "ID0R" && value < 0.05 ? 0 : value) : nil
        case .volts: return (0..<300).contains(value) ? (key == "VD0R" && value < 0.4 ? 0 : value) : nil
        case .watts where key == "PSTR": return value > 0 ? value : nil
        case .rpm: return (0...65535).contains(value) ? value : nil
        default: return value >= 0 ? value : nil
        }
    }

    static var hostIsM1: Bool {
        var bytes = [CChar](repeating: 0, count: 128)
        var size = bytes.count
        guard sysctlbyname("machdep.cpu.brand_string", &bytes, &size, nil, 0) == 0 else { return false }
        let brand = bytes.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        return brand == "Apple M1" || brand.hasPrefix("Apple M1 ")
    }
}
