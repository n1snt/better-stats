import AppKit
import Combine

enum StressTestTarget: String, CaseIterable {
    case efficiency = "Efficiency CPU workload"
    case performance = "Performance CPU workload"
    case gpu = "GPU"
}

struct StressTestBudget: Sendable {
    static let seconds = 10
    let deadline: DispatchTime
    let cancellation = Progress(parent: nil, userInfo: nil)

    var canContinue: Bool { !cancellation.isCancelled && .now() < deadline }
}

@MainActor
final class StressTestSession: NSObject, ObservableObject {
    typealias Completion = @MainActor @Sendable (String?) -> Void
    typealias Launch = @MainActor (StressTestTarget, StressTestBudget, @escaping Completion) -> Void

    @Published private(set) var active: StressTestTarget?
    @Published private(set) var failure: String?
    weak var anchor: NSView?
    private let launch: Launch
    private var budget: StressTestBudget?

    init(launch: @escaping Launch = StressTestWorkload.start) { self.launch = launch }

    deinit { budget?.cancellation.cancel() }

    func start(_ target: StressTestTarget) {
        guard active == nil else { return }
        guard let window = anchor?.window else { failure = "Open Settings to run a stress test."; return }
        let budget = StressTestBudget(deadline: .now() + .seconds(StressTestBudget.seconds))
        self.budget = budget
        active = target
        failure = nil
        NotificationCenter.default.addObserver(self, selector: #selector(windowClosing(_:)),
                                               name: NSWindow.willCloseNotification, object: window)
        launch(target, budget) { [weak self] error in
            guard let self, self.budget?.cancellation === budget.cancellation else { return }
            self.stop()
            self.failure = error
        }
    }

    @objc private func windowClosing(_ notification: Notification) { stop() }

    func stop() {
        guard let budget else { return }
        budget.cancellation.cancel()
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
        self.budget = nil
        active = nil
    }
}
