import XCTest
@testable import RouteProbeCore

final class VerdictTests: XCTestCase {
    private func snapshot(_ outputs: [PortInfo], channels: Int) -> RouteSnapshot {
        RouteSnapshot(capturedAt: Date(timeIntervalSince1970: 1_800_000_000),
                      category: SessionConfig.multiRoute, mode: SessionConfig.modeDefault,
                      categoryOptions: 1, outputs: outputs, sampleRate: 48000,
                      ioBufferDuration: 0.005, outputLatency: 0.12,
                      outputNumberOfChannels: channels, maximumOutputNumberOfChannels: channels,
                      routeSharingPolicy: 0)
    }

    private func port(_ uid: String, _ type: String) -> PortInfo {
        PortInfo(portType: type, portName: uid, uid: uid, channels: [
            ChannelInfo(name: "L", channelNumber: 1, owningPortUID: uid, label: 1),
            ChannelInfo(name: "R", channelNumber: 2, owningPortUID: uid, label: 2),
        ])
    }

    private var perPort: Scenario { ScenarioCatalog.scenario(id: "multiroute-usb-bt-discrete")! }

    private func run(_ outputs: [PortInfo], _ first: EarObservation, _ second: EarObservation,
                     scenario: Scenario? = nil, failure: String? = nil) -> ScenarioRun {
        let s = scenario ?? perPort
        let snap = snapshot(outputs, channels: outputs.count * 2)
        let plan = ChannelPlan.make(distribution: s.distribution, outputs: outputs,
                                    hardwareChannelCount: outputs.count * 2)
        return ScenarioRun(scenario: s, snapshot: snap, plan: plan, failure: failure,
                           first: first, second: second)
    }

    private let onlyA = EarObservation(left: .toneA, right: .toneA)
    private let onlyB = EarObservation(left: .toneB, right: .toneB)

    func testIndependentConfirmed() {
        let r = run([port("usb", "USBAudio"), port("bt", "BluetoothA2DPOutput")], onlyA, onlyB)
        XCTAssertEqual(r.verdict, .independentConfirmed)
        XCTAssertTrue(r.independentPortsAreMusicQuality)
    }

    func testIndependentWithSwappedHeadphoneOrder() {
        let r = run([port("usb", "USBAudio"), port("bt", "BluetoothA2DPOutput")], onlyB, onlyA)
        XCTAssertEqual(r.verdict, .independentConfirmed)
    }

    func testIndependentButHFPIsNotMusicQuality() {
        let r = run([port("usb", "USBAudio"), port("bt", "BluetoothHFP")], onlyA, onlyB)
        XCTAssertEqual(r.verdict, .independentConfirmed)
        XCTAssertFalse(r.independentPortsAreMusicQuality)
    }

    func testMirroredIsShared() {
        let lr = EarObservation(left: .toneA, right: .toneB)
        let s = ScenarioCatalog.scenario(id: "sharing-left-right")!
        XCTAssertEqual(run([port("bt", "BluetoothA2DPOutput")], lr, lr, scenario: s).verdict, .sharedStream)
    }

    func testDifferentSoundsOnSinglePortIsNotIndependent() {
        let r = run([port("bt", "BluetoothA2DPOutput")], onlyA, EarObservation(left: .both, right: .toneA))
        XCTAssertEqual(r.verdict, .singleEndpoint)
    }

    func testOneDeviceAndSilence() {
        let silent = EarObservation(left: .silence, right: .silence)
        let ports = [port("usb", "USBAudio"), port("bt", "BluetoothA2DPOutput")]
        XCTAssertEqual(run(ports, onlyA, silent).verdict, .oneDeviceOnly)
        XCTAssertEqual(run(ports, silent, silent).verdict, .noAudio)
    }

    func testUnansweredAndFailure() {
        let ports = [port("usb", "USBAudio"), port("bt", "BluetoothA2DPOutput")]
        XCTAssertEqual(run(ports, onlyA, EarObservation()).verdict, .inconclusive)
        XCTAssertEqual(run(ports, onlyA, onlyB, failure: "!cat").verdict, .configurationFailed)
    }

    func testMixedEarsAreInconclusive() {
        let ports = [port("usb", "USBAudio"), port("bt", "BluetoothA2DPOutput")]
        XCTAssertEqual(run(ports, onlyA, EarObservation(left: .both, right: .toneB)).verdict, .inconclusive)
    }

    func testReportConclusionAndRoundTrip() throws {
        let ports = [port("usb", "USBAudio"), port("bt", "BluetoothA2DPOutput")]
        let lr = EarObservation(left: .toneA, right: .toneB)
        let shared = run([port("bt", "BluetoothA2DPOutput")], lr, lr,
                         scenario: ScenarioCatalog.scenario(id: "sharing-left-right")!)
        let device = DeviceInfo(model: "iPhone18,1", systemVersion: "27.1", appVersion: "1.0 (1)")
        let created = Date(timeIntervalSince1970: 1_800_000_000)

        var report = ProbeReport(createdAt: created, device: device,
                                 listeningDevices: ListeningDevices(), runs: [shared])
        XCTAssertEqual(report.conclusion, .sharedOnly)

        report.runs.append(run(ports, onlyA, onlyB))
        XCTAssertEqual(report.conclusion, .independentMusicQuality)

        let decoded = try ProbeReport.decode(report.jsonData())
        XCTAssertEqual(decoded, report)
        XCTAssertTrue(report.markdown().contains("independentMusicQuality"))

        let empty = ProbeReport(createdAt: created, device: device,
                                listeningDevices: ListeningDevices(), runs: [])
        XCTAssertEqual(empty.conclusion, .notEnoughData)
    }

    func testCatalogIsWellFormed() {
        let ids = ScenarioCatalog.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(ScenarioCatalog.all.contains { $0.session.category == SessionConfig.multiRoute })
        let effectDeck = ScenarioCatalog.scenario(id: "effectdeck-session-per-port")!
        XCTAssertEqual(effectDeck.session.options.map(\.mask).reduce(0, |), 0x1 | 0x8 | 0x20)
        XCTAssertTrue(ScenarioCatalog.all.filter { $0.session.category == SessionConfig.multiRoute }
            .allSatisfy { !$0.session.options.contains(.allowBluetoothA2DP) })
    }
}
