import XCTest
@testable import RouteProbeCore

final class ChannelPlanTests: XCTestCase {
    private func port(_ uid: String, type: String = "BluetoothA2DPOutput", channels: Int) -> PortInfo {
        PortInfo(portType: type, portName: uid, uid: uid,
                 channels: (0..<channels).map {
                     ChannelInfo(name: "\(uid)-\($0)", channelNumber: $0 + 1, owningPortUID: uid, label: 0)
                 })
    }

    func testPerPortUsesChannelDescriptions() {
        let outputs = [port("usb", type: "USBAudio", channels: 2), port("bt", channels: 2)]
        let plan = ChannelPlan.make(distribution: .perPort, outputs: outputs, hardwareChannelCount: 4)
        XCTAssertEqual(plan.basis, .channelDescriptions)
        XCTAssertEqual(plan.assignments, [.a, .a, .b, .b])
        XCTAssertEqual(plan.channelOwners, ["usb", "usb", "bt", "bt"])
        XCTAssertEqual(plan.portIdentities, ["usb": .a, "bt": .b])
        XCTAssertEqual(plan.stereoSourceChannelMap, [0, 0, 1, 1])
    }

    func testPerPortUnevenChannelCounts() {
        let outputs = [port("hdmi", type: "HDMIOutput", channels: 6), port("bt", channels: 2)]
        let plan = ChannelPlan.make(distribution: .perPort, outputs: outputs, hardwareChannelCount: 8)
        XCTAssertEqual(plan.assignments, [.a, .a, .a, .a, .a, .a, .b, .b])
    }

    func testFallsBackToEvenSplitWhenDescriptionsMismatch() {
        let outputs = [port("x", channels: 0), port("y", channels: 0)]
        let plan = ChannelPlan.make(distribution: .perPort, outputs: outputs, hardwareChannelCount: 4)
        XCTAssertEqual(plan.basis, .evenSplitFallback)
        XCTAssertEqual(plan.assignments, [.a, .a, .b, .b])
    }

    func testOddFallbackGivesRemainderToLastPort() {
        let outputs = [port("x", channels: 0), port("y", channels: 0)]
        let plan = ChannelPlan.make(distribution: .perPort, outputs: outputs, hardwareChannelCount: 3)
        XCTAssertEqual(plan.assignments, [.a, .b, .b])
    }

    func testThirdPortIsSilent() {
        let outputs = [port("p", channels: 2), port("q", channels: 2), port("r", channels: 2)]
        let plan = ChannelPlan.make(distribution: .perPort, outputs: outputs, hardwareChannelCount: 6)
        XCTAssertEqual(plan.assignments, [.a, .a, .b, .b, nil, nil])
        XCTAssertEqual(plan.stereoSourceChannelMap, [0, 0, 1, 1, -1, -1])
    }

    func testSinglePortCannotSeparate() {
        let plan = ChannelPlan.make(distribution: .perPort, outputs: [port("bt", channels: 2)],
                                    hardwareChannelCount: 2)
        XCTAssertEqual(plan.basis, .singlePort)
        XCTAssertEqual(plan.assignments, [.a, .a])
    }

    func testLeftRightAndAllA() {
        let outputs = [port("bt", channels: 2)]
        XCTAssertEqual(ChannelPlan.make(distribution: .leftRight, outputs: outputs,
                                        hardwareChannelCount: 2).assignments, [.a, .b])
        XCTAssertEqual(ChannelPlan.make(distribution: .leftRight, outputs: outputs,
                                        hardwareChannelCount: 1).assignments, [.a])
        XCTAssertEqual(ChannelPlan.make(distribution: .allA, outputs: outputs,
                                        hardwareChannelCount: 2).assignments, [.a, .a])
    }

    func testEmptyRoute() {
        let plan = ChannelPlan.make(distribution: .perPort, outputs: [], hardwareChannelCount: 0)
        XCTAssertEqual(plan.basis, .empty)
        XCTAssertTrue(plan.assignments.isEmpty)
    }

    func testPortKindClassification() {
        XCTAssertEqual(PortKind(rawPortType: "BluetoothA2DPOutput"), .bluetoothA2DP)
        XCTAssertTrue(PortKind(rawPortType: "BluetoothLE").isMusicQualityBluetooth)
        XCTAssertFalse(PortKind(rawPortType: "BluetoothHFP").isMusicQualityBluetooth)
        XCTAssertEqual(PortKind(rawPortType: "USBAudio"), .usb)
        XCTAssertEqual(PortKind(rawPortType: "Something"), .other)
    }
}
