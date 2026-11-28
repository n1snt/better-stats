import CryptoKit
import Foundation

enum StressTestWorkload {
    @MainActor
    static func start(_ target: StressTestTarget, budget: StressTestBudget,
                      finished: @escaping StressTestSession.Completion) {
        if target == .gpu {
            DispatchQueue.global(qos: .userInitiated).async {
                let error = StressTestMetal.run(budget)
                DispatchQueue.main.async { finished(error) }
            }
            return
        }

        let qos: DispatchQoS = target == .efficiency ? .background : .userInitiated
        let queue = DispatchQueue.global(qos: qos.qosClass)
        let group = DispatchGroup()
        let workers = min(4, ProcessInfo.processInfo.activeProcessorCount)
        guard workers > 0 else { finished("No active CPU workers are available."); return }
        for _ in 0..<workers {
            queue.async(group: group, qos: qos, flags: .enforceQoS) {
                var block = Data(repeating: 0, count: 65_536)
                while budget.canContinue {
                    block[0] = SHA256.hash(data: block).withUnsafeBytes { $0[0] }
                }
            }
        }
        group.notify(queue: .main) { finished(nil) }
    }
}
