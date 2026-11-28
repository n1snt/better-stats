import Foundation
import IOKit

public enum GPUSetting: String {
    case device = "GPU_gpu", processes = "GPU_processes", processInterval = "GPU_updateTopInterval"
    case showType = "GPU_showType"
}

public struct GPUDevice: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let kind: String
    public let registryID: UInt64

    public static func discover() -> [Self] {
        var devices: [Self] = []
        var cache: [UInt64: Self] = [:]
        return visit(cache: &cache) { _, device in devices.append(device) } ? devices : []
    }

    /// The handle is borrowed only for the duration of the callback.
    @discardableResult
    public static func visit(cache: inout [UInt64: Self], _ body: (io_service_t, Self) -> Void) -> Bool {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iter) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(iter) }
        var current: [UInt64: Self] = [:]
        while case let service = IOIteratorNext(iter), service != 0 {
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS else { continue }
            if let known = cache[id] {
                current[id] = known
                body(service, known)
                continue
            }
            guard let path = IORegistryEntryCopyPath(service, kIOServicePlane)?.takeRetainedValue() as String? else { continue }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue()
            }
            let ioClass = property("IOClass") as? String ?? "GPU"
            let model = IORegistryEntrySearchCFProperty(service, kIOServicePlane, "model" as CFString, nil,
                IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents))
            let name = model as? String ?? (model as? Data).flatMap { String(data: $0, encoding: .utf8) }?
                .trimmingCharacters(in: .controlCharacters) ?? ioClass
            let kind: String
            switch ioClass.lowercased() {
            case let c where c.contains("intel") || c.contains("agx"): kind = "Integrated"
            case let c where c.contains("amd") || c.contains("nvidia") || c == "nvaccelerator":
                kind = (property("Removable") as? Bool) == true ? "External" : "Discrete"
            default: kind = "Unknown"
            }
            let device = Self(id: path, name: name, kind: kind, registryID: id)
            current[id] = device
            body(service, device)
        }
        cache = current
        return IOIteratorIsValid(iter) != 0
    }
}
