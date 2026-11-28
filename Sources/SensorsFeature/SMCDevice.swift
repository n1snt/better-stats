// AppleSMC wire protocol adapted from Stats/SMC/smc.swift, © 2021 Serhiy Mytrovtsiy.
// The Stats MIT license is reproduced in SensorCatalog.swift.
import Foundation
import IOKit

protocol SensorSource {
    func value(_ key: String) -> Double?
    func isAbsent(_ key: String) -> Bool
    func keys() throws -> [String]
}

enum SMCError: Error {
    case unavailable, invalidReply, kernel(kern_return_t), firmware(UInt8)
}

// AppleSMCUserClient selector 2 takes an 80-byte native-endian frame.
private struct SMCFrame {
    var key: UInt32 = 0
    var versionAndPowerLimits: (UInt32, UInt32, UInt32, UInt32, UInt32, UInt32) = (0,0,0,0,0,0)
    var size: UInt32 = 0
    var type: UInt32 = 0
    var attributesAndPadding: UInt32 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var command: UInt8 = 0
    var padding: UInt8 = 0
    var index: UInt32 = 0
    var payload: (UInt64, UInt64, UInt64, UInt64) = (0,0,0,0)
}

final class SMCDevice: SensorSource {
    private let connection: io_connect_t
    private var info: [UInt32: (type: UInt32, size: UInt32)] = [:]
    private var absent = Set<UInt32>()

    init() throws {
        guard MemoryLayout<SMCFrame>.size == 80, MemoryLayout<SMCFrame>.offset(of: \.payload) == 48 else {
            throw SMCError.invalidReply
        }
        let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard device != 0 else { throw SMCError.unavailable }
        defer { IOObjectRelease(device) }
        var port: io_connect_t = 0
        let status = IOServiceOpen(device, mach_task_self_, 0, &port)
        guard status == kIOReturnSuccess else { throw SMCError.kernel(status) }
        connection = port
    }

    deinit { IOServiceClose(connection) }

    func isAbsent(_ key: String) -> Bool {
        key.utf8.count == 4 && absent.contains(key.utf8.reduce(UInt32.zero) { $0 << 8 | UInt32($1) })
    }

    private func call(_ input: inout SMCFrame) throws -> SMCFrame {
        var output = SMCFrame()
        var size = MemoryLayout<SMCFrame>.size
        let status = IOConnectCallStructMethod(connection, 2, &input, MemoryLayout<SMCFrame>.size, &output, &size)
        guard status == kIOReturnSuccess else { throw SMCError.kernel(status) }
        guard size == MemoryLayout<SMCFrame>.size else { throw SMCError.invalidReply }
        guard output.result == 0 else { throw SMCError.firmware(output.result) }
        return output
    }

    func value(_ key: String) -> Double? {
        guard key.utf8.count == 4, key.utf8.allSatisfy({ (32...126).contains($0) }) else { return nil }
        let code = key.utf8.reduce(UInt32.zero) { $0 << 8 | UInt32($1) }
        absent.remove(code)
        var request = SMCFrame(key: code)
        do {
            if info[code] == nil {
                request.command = 9
                let metadata: SMCFrame
                do { metadata = try call(&request) }
                catch SMCError.firmware(0x84) { absent.insert(code); return nil }
                guard (1...32).contains(metadata.size) else { return nil }
                info[code] = (metadata.type, metadata.size)
            }
            guard let metadata = info[code] else { return nil }
            request.size = metadata.size
            request.command = 5
            var reply = try call(&request)
            return withUnsafeBytes(of: &reply.payload) {
                SMCNumber.decode(type: metadata.type, bytes: UnsafeRawBufferPointer(rebasing: $0.prefix(Int(metadata.size))))
            }
        } catch {
            info.removeValue(forKey: code)
            return nil
        }
    }

    func keys() throws -> [String] {
        guard let raw = value("#KEY"), let count = UInt32(exactly: raw), (1...65536).contains(count) else {
            throw SMCError.invalidReply
        }
        var result: [String] = []
        for index in 0..<count {
            var request = SMCFrame(command: 8, index: index)
            var code = try call(&request).key.bigEndian
            if let key = withUnsafeBytes(of: &code, { String(bytes: $0, encoding: .ascii) }) {
                result.append(key)
            }
        }
        return result
    }
}
