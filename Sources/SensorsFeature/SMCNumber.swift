enum SMCNumber {
    static func decode(type: UInt32, bytes: UnsafeRawBufferPointer) -> Double? {
        switch (type, bytes.count) {
        case (0x75693820, 1): return Double(bytes[0])                      // ui8
        case (0x75693136, 2): return Double(UInt16(bigEndian: bytes.loadUnaligned(as: UInt16.self)))
        case (0x75693332, 4): return Double(UInt32(bigEndian: bytes.loadUnaligned(as: UInt32.self)))
        case (0x666c7420, 4):                                              // flt
            let value = bytes.loadUnaligned(as: Float.self)
            return value.isFinite ? Double(value) : nil
        default: break
        }
        // spXY and fpXY encode X integral and Y fractional bits in hex.
        guard bytes.count == 2,
              let integral = hex(UInt8(truncatingIfNeeded: type >> 8)),
              let fractional = hex(UInt8(truncatingIfNeeded: type)) else { return nil }
        let bits = UInt16(bigEndian: bytes.loadUnaligned(as: UInt16.self))
        let scale = Double(1 << fractional)
        switch (type >> 16, integral + fractional) {
        case (0x7370, 15): return Double(Int16(bitPattern: bits)) / scale
        case (0x6670, 16): return Double(bits) / scale
        default: return nil
        }
    }

    private static func hex(_ c: UInt8) -> Int? {
        switch c {
        case 48...57: return Int(c - 48)
        case 97...102: return Int(c - 87)
        default: return nil
        }
    }
}
