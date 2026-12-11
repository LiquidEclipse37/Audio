import Foundation

public struct ScenarioRun: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var scenario: Scenario
    public var snapshot: RouteSnapshot?
    public var plan: ChannelPlan?
    public var failure: String?
    public var first: EarObservation
    public var second: EarObservation
    public var notes: String
    /// Route changes and interruptions seen while the run was active.
    public var events: [String]

    public init(id: UUID = UUID(), scenario: Scenario, snapshot: RouteSnapshot? = nil,
                plan: ChannelPlan? = nil, failure: String? = nil,
                first: EarObservation = EarObservation(), second: EarObservation = EarObservation(),
                notes: String = "", events: [String] = []) {
        self.id = id
        self.scenario = scenario
        self.snapshot = snapshot
        self.plan = plan
        self.failure = failure
        self.first = first
        self.second = second
        self.notes = notes
        self.events = events
    }

    public var verdict: Verdict {
        VerdictRules.evaluate(scenario: scenario, snapshot: snapshot, plan: plan,
                              failure: failure, first: first, second: second)
    }

    /// Independent output is only useful for this project if both ports can carry music.
    public var independentPortsAreMusicQuality: Bool {
        guard verdict == .independentConfirmed, let snapshot else { return false }
        return snapshot.outputs.allSatisfy { !$0.kind.isBluetooth || $0.kind.isMusicQualityBluetooth }
    }
}

public struct DeviceInfo: Codable, Equatable, Sendable {
    public var model: String
    public var systemVersion: String
    public var appVersion: String

    public init(model: String, systemVersion: String, appVersion: String) {
        self.model = model
        self.systemVersion = systemVersion
        self.appVersion = appVersion
    }
}

public struct ProbeReport: Codable, Equatable, Sendable {
    public static let schemaVersion = 1

    public var schemaVersion: Int
    public var createdAt: Date
    public var device: DeviceInfo
    public var listeningDevices: ListeningDevices
    public var runs: [ScenarioRun]

    public init(createdAt: Date, device: DeviceInfo, listeningDevices: ListeningDevices,
                runs: [ScenarioRun]) {
        self.schemaVersion = Self.schemaVersion
        self.createdAt = createdAt
        self.device = device
        self.listeningDevices = listeningDevices
        self.runs = runs
    }

    public enum Conclusion: String, Codable, Sendable {
        /// A run proved two independent music-quality outputs.
        case independentMusicQuality
        /// Independent output worked, but at least one Bluetooth port was HFP.
        case independentDegraded
        /// Every answered run that reached both headphones was mirrored.
        case sharedOnly
        case notEnoughData
    }

    public var conclusion: Conclusion {
        let independent = runs.filter { $0.verdict == .independentConfirmed }
        if independent.contains(where: \.independentPortsAreMusicQuality) { return .independentMusicQuality }
        if !independent.isEmpty { return .independentDegraded }
        if runs.contains(where: { $0.verdict == .sharedStream }) { return .sharedOnly }
        return .notEnoughData
    }

    public func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> ProbeReport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ProbeReport.self, from: data)
    }

    public func markdown() -> String {
        var out: [String] = []
        out.append("# EffectDeck routing probe report")
        out.append("")
        out.append("- Device: \(device.model), iOS \(device.systemVersion), probe \(device.appVersion)")
        out.append("- Headphone 1: \(listeningDevices.first)")
        out.append("- Headphone 2: \(listeningDevices.second)")
        out.append("- Conclusion: **\(conclusion.rawValue)**")
        out.append("")
        out.append("| Scenario | Ports | Channels | Verdict |")
        out.append("|---|---|---|---|")
        for run in runs {
            let ports = run.snapshot?.outputs.map { "\($0.portName) (\($0.portType))" }
                .joined(separator: "; ") ?? "-"
            let channels = run.snapshot.map {
                "\($0.outputNumberOfChannels)/\($0.maximumOutputNumberOfChannels)"
            } ?? "-"
            out.append("| \(run.scenario.title) | \(ports) | \(channels) | \(run.verdict.summary) |")
        }
        for run in runs where run.failure != nil || !run.notes.isEmpty {
            out.append("")
            out.append("## \(run.scenario.title)")
            if let failure = run.failure { out.append("- Failure: \(failure)") }
            if !run.notes.isEmpty { out.append("- Notes: \(run.notes)") }
        }
        out.append("")
        return out.joined(separator: "\n")
    }
}
