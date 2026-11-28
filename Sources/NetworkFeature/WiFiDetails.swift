import CoreWLAN
import Foundation

/// Current association only: never scan nearby networks or request location authorization.
public struct WiFiDetails: Sendable {
    public let ssid, bssid: String?
    public let rssiDBm, noiseDBm, channel: Int?
    public let transmitMbps: Double?
    public let standard: String?
    public let mode, security: String?
    public let bandGHz: Double?
    public let widthMHz: Int?

    public static func read(on name: String?) -> Self? {
        guard let name, let device = CWWiFiClient.shared().interface(withName: name),
              device.interfaceName == name, device.powerOn(), let channel = device.wlanChannel() else { return nil }
        let signal = device.rssiValue(), noise = device.noiseMeasurement(), speed = device.transmitRate()
        let standards = ["", "802.11a", "802.11b", "802.11g", "802.11n", "802.11ac", "802.11ax", "802.11be"]
        let phy = device.activePHYMode().rawValue
        let modes = ["", "Station", "IBSS", "Host AP"]
        let securityTypes = ["Open", "WEP", "WPA Personal", "WPA Personal mixed", "WPA2 Personal", "Personal", "Dynamic WEP",
                             "WPA Enterprise", "WPA Enterprise mixed", "WPA2 Enterprise", "Enterprise", "WPA3 Personal",
                             "WPA3 Enterprise", "WPA3 transition", "OWE", "OWE transition"]
        let mode = device.interfaceMode().rawValue, security = device.security().rawValue
        let band: Double? = switch channel.channelBand.rawValue {
        case 1: 2.4; case 2: 5; case 3: 6; default: nil
        }
        let width: Int? = switch channel.channelWidth.rawValue {
        case 1: 20; case 2: 40; case 3: 80; case 4: 160; default: nil
        }
        func identifier(_ raw: String?) -> String? {
            guard let raw, !raw.isEmpty, !["<redacted>", "<hidden>", "00:00:00:00:00:00"].contains(raw.lowercased()) else { return nil }
            return raw
        }
        return Self(ssid: identifier(device.ssid()), bssid: identifier(device.bssid()),
                    rssiDBm: (-127 ... -1).contains(signal) ? signal : nil,
                    noiseDBm: (-127 ... -1).contains(noise) ? noise : nil,
                    channel: channel.channelNumber > 0 ? channel.channelNumber : nil,
                    transmitMbps: speed.isFinite && speed > 0 ? speed : nil,
                    standard: phy > 0 && standards.indices.contains(phy) ? standards[phy] : nil,
                    mode: mode > 0 && modes.indices.contains(mode) ? modes[mode] : nil,
                    security: securityTypes.indices.contains(security) ? securityTypes[security] : nil,
                    bandGHz: band, widthMHz: width)
    }
}
