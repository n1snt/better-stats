import XCTest
@testable import SensorsFeature

final class SMCNumberTests: XCTestCase {
    private func decode(_ type: String, _ bytes: [UInt8]) -> Double? {
        bytes.withUnsafeBytes { SMCNumber.decode(type: type.utf8.reduce(0) { $0 << 8 | UInt32($1) }, bytes: $0) }
    }

    // Positive and unsigned cases ported from Stats/Tests/SMC.swift (MIT).
    func testUnsignedAndFixedPointDecoders() {
        XCTAssertEqual(decode("ui8 ", [255]), 255)
        XCTAssertEqual(decode("ui16", [0x12,0x34]), 4660)
        XCTAssertEqual(decode("ui32", [0x12,0x34,0x56,0x78]), 305419896)
        XCTAssertEqual(decode("ui32", [255,255,255,255]), 4294967295)
        for (type, divisor): (String, Double) in [
            ("sp1e",16384), ("sp3c",4096), ("sp4b",2048), ("sp5a",1024), ("sp69",512),
            ("sp78",256), ("sp87",128), ("sp96",64), ("spa5",32), ("spb4",16), ("spf0",1)
        ] {
            XCTAssertEqual(decode(type, [0x12,0x34]), 4660 / divisor, type)
        }
        XCTAssertEqual(decode("sp78", [0xff,0x80]), -0.5)
        XCTAssertEqual(decode("fpe2", [0x0f,0xa1]), 1000.25)
    }

    func testFloatsAndBadPayloads() {
        for value: Float in [-12.5, 1.25, 6000] {
            XCTAssertEqual(decode("flt ", withUnsafeBytes(of: value) { Array($0) }), Double(value))
        }
        for value: Float in [.infinity, .nan] {
            XCTAssertNil(decode("flt ", withUnsafeBytes(of: value) { Array($0) }))
        }
        XCTAssertNil(decode("flt ", [0,0]))
        XCTAssertNil(decode("xxxx", [1,2,3,4]))
        XCTAssertNil(decode("ui8 ", [0,1]))
    }
}
