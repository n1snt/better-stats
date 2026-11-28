import AppKit
import Darwin

/// Birth identity from the same libproc record as the displayed CPU or memory value.
public enum ProcessStart: Hashable, Sendable {
    case wallClock(seconds: UInt64, microseconds: UInt64)
    case absolute(UInt64)

    func matches(_ pid: pid_t) -> Bool {
        guard pid > 1 else { return false }
        switch self {
        case let .wallClock(seconds, microseconds):
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout.size(ofValue: info))
            return seconds > 0 && proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size
                && info.pbi_pid == UInt32(pid) && info.pbi_start_tvsec == seconds && info.pbi_start_tvusec == microseconds
        case let .absolute(ticks):
            var info = rusage_info_v1()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V1, $0) }
            }
            return ticks > 0 && status == 0 && info.ri_proc_start_abstime == ticks
        }
    }
}

@MainActor
struct PopupProcessQuit {
    let name: String
    let pid: pid_t
    let isCurrent: () -> Bool
    let request: () -> Bool

    static func target(for row: PopupRow) -> Self? {
        guard let pid = row.processID, pid > 1, pid != getpid(), let start = row.processStart,
              let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy != .prohibited,
              let name = app.localizedName, start.matches(pid), !app.isTerminated else { return nil }
        return .init(name: name, pid: pid, isCurrent: {
            guard !app.isTerminated, start.matches(pid), let current = NSRunningApplication(processIdentifier: pid)
            else { return false }
            return app.isEqual(current)
        }, request: { app.terminate() }) // Address the captured application instance, never a numeric PID.
    }

    /// A nil result is cancellation, not a failure.
    func perform(confirm: () -> Bool) -> Bool? {
        guard isCurrent() else { return false }
        guard confirm() else { return nil }
        return isCurrent() && request()
    }

    func showConfirmation() {
        let result = perform {
            let alert = NSAlert()
            alert.messageText = "Quit \(name)?"
            alert.informativeText = "Ask \(name) (PID \(pid)) to quit. Unsaved work may be lost."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Quit")
            return alert.runModal() == .alertSecondButtonReturn
        }
        if result == false {
            let alert = NSAlert()
            alert.messageText = "Couldn’t quit \(name)"
            alert.informativeText = "The original application is no longer running or didn’t accept the quit request."
            alert.runModal()
        }
    }
}
