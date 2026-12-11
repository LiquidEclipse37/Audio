import AVFoundation
import Foundation
import RouteProbeCore
import UIKit

@MainActor
final class ProbeModel: ObservableObject {
    @Published var devices: ListeningDevices { didSet { persist() } }
    @Published private(set) var runs: [ScenarioRun] { didSet { persist() } }
    @Published private(set) var liveRoute: RouteSnapshot
    @Published private(set) var activeRunID: UUID?
    @Published private(set) var lastStartInfo: String?

    private let tones = ToneEngine()
    private var observers: [NSObjectProtocol] = []
    private static let devicesKey = "listeningDevices"
    private static let runsKey = "runs"

    init() {
        let defaults = UserDefaults.standard
        devices = defaults.data(forKey: Self.devicesKey)
            .flatMap { try? JSONDecoder().decode(ListeningDevices.self, from: $0) } ?? ListeningDevices()
        runs = defaults.data(forKey: Self.runsKey)
            .flatMap { try? JSONDecoder().decode([ScenarioRun].self, from: $0) } ?? []
        liveRoute = SessionDriver.snapshot()
        observe()
    }

    func latestRun(for scenario: Scenario) -> ScenarioRun? {
        runs.last { $0.scenario.id == scenario.id }
    }

    func isActive(_ run: ScenarioRun) -> Bool { run.id == activeRunID }

    func start(_ scenario: Scenario) {
        stop()
        var run = ScenarioRun(scenario: scenario)
        do {
            try SessionDriver.apply(scenario.session)
            let snapshot = SessionDriver.snapshot()
            let plan = ChannelPlan.make(distribution: scenario.distribution, outputs: snapshot.outputs,
                                        hardwareChannelCount: snapshot.outputNumberOfChannels)
            run.snapshot = snapshot
            run.plan = plan
            let started = try tones.start(plan: plan, strategy: scenario.strategy)
            var info = "engine \(started.hardwareChannels) ch @ \(Int(started.sampleRate)) Hz"
            if started.hardwareChannels != plan.channelCount {
                info += "; plan had \(plan.channelCount) ch"
                run.events.append("engine channels \(started.hardwareChannels) != session \(plan.channelCount)")
            }
            if let map = started.appliedChannelMap {
                info += "; channel map \(map)"
                run.events.append("channel map applied \(map)")
            }
            lastStartInfo = info
            activeRunID = run.id
        } catch {
            run.failure = SessionDriver.describe(error)
            run.snapshot = run.snapshot ?? SessionDriver.snapshot()
            tones.stop()
            lastStartInfo = nil
        }
        runs.append(run)
        liveRoute = SessionDriver.snapshot()
    }

    func stop() {
        guard activeRunID != nil || tones.isRunning else { return }
        tones.stop()
        SessionDriver.deactivate()
        activeRunID = nil
        liveRoute = SessionDriver.snapshot()
    }

    func update(_ run: ScenarioRun) {
        guard let index = runs.firstIndex(where: { $0.id == run.id }) else { return }
        runs[index] = run
    }

    func delete(_ run: ScenarioRun) {
        if isActive(run) { stop() }
        runs.removeAll { $0.id == run.id }
    }

    func clearRuns() {
        stop()
        runs.removeAll()
    }

    func refreshRoute() { liveRoute = SessionDriver.snapshot() }

    func report() -> ProbeReport {
        ProbeReport(createdAt: Date(), device: Self.deviceInfo(), listeningDevices: devices, runs: runs)
    }

    /// Writes the JSON and Markdown report to a temporary directory for sharing.
    func exportFiles() throws -> [URL] {
        let report = report()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("RouteProbeExport", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: report.createdAt).replacingOccurrences(of: ":", with: "-")
        let json = dir.appendingPathComponent("route-probe-\(stamp).json")
        let markdown = dir.appendingPathComponent("route-probe-\(stamp).md")
        try report.jsonData().write(to: json)
        try Data(report.markdown().utf8).write(to: markdown)
        return [json, markdown]
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(devices), forKey: Self.devicesKey)
        defaults.set(try? JSONEncoder().encode(runs), forKey: Self.runsKey)
    }

    private func record(_ event: String) {
        liveRoute = SessionDriver.snapshot()
        guard let id = activeRunID, let index = runs.firstIndex(where: { $0.id == id }) else { return }
        let ports = liveRoute.outputs.map { "\($0.portType):\($0.portName)" }.joined(separator: ",")
        runs[index].events.append("\(ISO8601DateFormatter().string(from: Date())) \(event) out=[\(ports)]")
    }

    private func observe() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                            object: session, queue: .main) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 99
            MainActor.assumeIsolated { self?.record("routeChange reason=\(reason)") }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: session, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ?? 99
            MainActor.assumeIsolated { self?.record("interruption type=\(type)") }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.record("mediaServicesWereReset")
                self?.activeRunID = nil
            }
        })
    }

    static func deviceInfo() -> DeviceInfo {
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return DeviceInfo(model: model, systemVersion: UIDevice.current.systemVersion,
                          appVersion: "\(version) (\(build))")
    }
}
