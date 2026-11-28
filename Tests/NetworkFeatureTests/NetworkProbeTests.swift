import XCTest
@testable import NetworkFeature

final class NetworkProbeTests: XCTestCase {
    func testInvalidTargetsNeverLaunchTools() async {
        for invalid in ["", "-f", "foo;bar", "host\nother", "bad/name", ".invalid", "hello world"] {
            XCTAssertNil(NetworkProbes.pingTarget(invalid))
        }
        XCTAssertEqual(NetworkProbes.pingTarget("localhost"), "localhost")
        XCTAssertEqual(NetworkProbes.pingTarget("::1"), "::1")
        for invalid in ["file:///etc/hosts", "http://user:pass@localhost", "https://", "", "https://a b.test"] {
            XCTAssertNil(NetworkProbes.httpURL(invalid))
        }
        XCTAssertEqual(NetworkProbes.httpURL("localhost:8080/status")?.absoluteString, "https://localhost:8080/status")
        let rejected = await NetworkProbes.icmp(host: "-f")
        XCTAssertEqual(rejected, .unavailable)
    }

    func testPublicAddressValidatesFamilyAndResponse() {
        // Only the ipv4/ipv6 fields of Stats' IP service JSON are measurements.
        func address(_ json: String) -> String? { NetworkProbes.decodePublicAddress(Data(json.utf8))?.description }
        XCTAssertEqual(address(#"{"ipv4":"192.0.2.7"}"#), "192.0.2.7")
        XCTAssertEqual(address(#"{"ipv6":"2001:db8::1"}"#), "2001:db8::1")
        XCTAssertNil(address(#"{"ipv6":"192.0.2.7"}"#))
        XCTAssertNil(address(#"{"ipv4":"not an IP"}"#))
        XCTAssertNil(address("<html>error</html>"))
    }
}
