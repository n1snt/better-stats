import MonitoringCore
import XCTest

final class SamplingScheduleTests: XCTestCase {
    func testRequestReadsAnEnabledModuleOnceWithoutEnablingOthers() {
        var plan = SamplingSchedule()
        plan.configure([.sensors: .sixty, .ram: .ten], at: 0)
        _ = plan.takeDue(at: 0)
        plan.request(.cpu, at: 1)
        plan.request(.sensors, at: 2)
        XCTAssertEqual(plan.takeDue(at: 2), [.sensors])
        XCTAssertTrue(plan.takeDue(at: 2).isEmpty)
        XCTAssertEqual(plan.nextDeadline, 10)
    }

    func testReadersShareWakeupWhenDueAndSkipMissedTicks() {
        var plan = SamplingSchedule()
        plan.configure([.cpu: .one, .sensors: .five], at: 20)
        XCTAssertEqual(plan.takeDue(at: 20), [.cpu, .sensors])
        XCTAssertEqual(plan.takeDue(at: 21), [.cpu])
        XCTAssertEqual(plan.takeDue(at: 30.4), [.cpu, .sensors])
        XCTAssertEqual(plan.nextDeadline, 31)
        XCTAssertTrue(plan.takeDue(at: 30.4).isEmpty)
    }

    func testDisablingLastModuleLeavesNoWakeups() {
        var plan = SamplingSchedule()
        plan.configure([.cpu: .two, .ram: .two], at: 0)
        _ = plan.takeDue(at: 0)
        plan.configure([.ram: .two], at: 1)
        XCTAssertEqual(plan.nextDeadline, 2)
        XCTAssertEqual(plan.takeDue(at: 2), [.ram])
        plan.configure([:], at: 3)
        XCTAssertNil(plan.nextDeadline)
    }

    func testChangingOneIntervalPreservesOtherDeadlines() {
        var plan = SamplingSchedule()
        plan.configure([.cpu: .five, .network: .two], at: 0)
        _ = plan.takeDue(at: 0)
        plan.configure([.cpu: .three, .network: .two], at: 1)
        XCTAssertEqual(plan.takeDue(at: 1), [.cpu])
        XCTAssertEqual(plan.nextDeadline, 2)
    }
}
