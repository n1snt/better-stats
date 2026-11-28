import Foundation

/// Fixed executable and argv (never a shell); a wedged diagnostic must not block sampling indefinitely.
final class NetworkTool: @unchecked Sendable {
    private let lock = NSLock()
    private let tool = Process()
    private var cancelled = false

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
        if tool.isRunning { tool.terminate() }
    }

    func execute(_ path: String, _ arguments: [String], timeout: TimeInterval = 4) throws -> (Int32, Data) {
        let output = Pipe()
        lock.lock()
        guard !cancelled else { lock.unlock(); throw CancellationError() }
        tool.executableURL = URL(fileURLWithPath: path)
        tool.arguments = arguments
        tool.environment = ["LC_ALL": "C"]
        tool.standardInput = FileHandle.nullDevice
        tool.standardOutput = output
        tool.standardError = FileHandle.nullDevice
        do { try tool.run() } catch { lock.unlock(); throw error }
        lock.unlock()
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.setEventHandler { self.cancel() }
        timer.schedule(deadline: .now() + timeout)
        timer.activate()
        defer { timer.cancel() }
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        tool.waitUntilExit()
        return (tool.terminationStatus, data)
    }
}
