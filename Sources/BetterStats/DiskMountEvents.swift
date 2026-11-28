import DiskArbitration
import Foundation

/// Disk Arbitration coalesces mount-table changes; no rediscovery or parent walks on a normal tick.
final class DiskMountEvents {
    private final class Change {
        var dirty = true
    }
    private let change = Change()
    private let queue = DispatchQueue(label: "BetterStats.disk.mounts")
    private let session = DASessionCreate(nil)

    init() {
        guard let session else { return }
        let context = Unmanaged.passUnretained(change).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, { _, raw in
            if let raw { Unmanaged<Change>.fromOpaque(raw).takeUnretainedValue().dirty = true }
        }, context)
        DARegisterDiskDisappearedCallback(session, nil, { _, raw in
            if let raw { Unmanaged<Change>.fromOpaque(raw).takeUnretainedValue().dirty = true }
        }, context)
        let keys = [kDADiskDescriptionVolumeNameKey, kDADiskDescriptionVolumePathKey] as CFArray
        DARegisterDiskDescriptionChangedCallback(session, nil, keys, { _, _, raw in
            if let raw { Unmanaged<Change>.fromOpaque(raw).takeUnretainedValue().dirty = true }
        }, context)
        DASessionSetDispatchQueue(session, queue)
    }

    func takeChanges() -> Bool {
        guard session != nil else { return true }
        return queue.sync {
            defer { change.dirty = false }
            return change.dirty
        }
    }

    deinit {
        if let session { DASessionSetDispatchQueue(session, nil) }
        queue.sync {} // Finish any callback holding the unretained context.
    }
}
