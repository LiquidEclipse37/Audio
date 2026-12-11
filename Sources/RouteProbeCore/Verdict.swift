import Foundation

/// What the listener reports for one ear of one headphone.
public enum Heard: String, Codable, CaseIterable, Sendable {
    case notAnswered, toneA, toneB, both, silence

    public var isSound: Bool { self == .toneA || self == .toneB || self == .both }
}

public struct EarObservation: Codable, Equatable, Sendable {
    public var left: Heard
    public var right: Heard

    public init(left: Heard = .notAnswered, right: Heard = .notAnswered) {
        self.left = left
        self.right = right
    }

    public var isAnswered: Bool { left != .notAnswered && right != .notAnswered }
    public var heardAnything: Bool { left.isSound || right.isSound }

    /// The only identity heard in both ears, or nil if mixed or silent.
    public var exclusiveIdentity: SignalIdentity? {
        switch (left, right) {
        case (.toneA, .toneA), (.toneA, .silence), (.silence, .toneA): return .a
        case (.toneB, .toneB), (.toneB, .silence), (.silence, .toneB): return .b
        default: return nil
        }
    }
}

/// The two physical headphones under test, named by the listener.
public struct ListeningDevices: Codable, Equatable, Sendable {
    public var first: String
    public var second: String

    public init(first: String = "AirPods Pro 3", second: String = "AirPods Max 2") {
        self.first = first
        self.second = second
    }
}

public enum Verdict: String, Codable, Sendable {
    /// Each headphone carried only its own tone through separate ports.
    case independentConfirmed
    /// Both headphones heard the same thing: one mirrored stream.
    case sharedStream
    /// Only one headphone produced sound.
    case oneDeviceOnly
    /// Neither headphone produced sound.
    case noAudio
    /// The route exposed a single output port, so separation could not be tried.
    case singleEndpoint
    /// `setCategory`/`setActive`/engine start threw.
    case configurationFailed
    /// Answers are missing or contradict the plan.
    case inconclusive

    public var summary: String {
        switch self {
        case .independentConfirmed: return "Independent output confirmed"
        case .sharedStream: return "Shared (mirrored) stream"
        case .oneDeviceOnly: return "Only one headphone played"
        case .noAudio: return "No audio on either headphone"
        case .singleEndpoint: return "Single output port; separation not possible"
        case .configurationFailed: return "Session configuration failed"
        case .inconclusive: return "Inconclusive"
        }
    }
}

public enum VerdictRules {
    public static func evaluate(scenario: Scenario, snapshot: RouteSnapshot?, plan: ChannelPlan?,
                                failure: String?, first: EarObservation,
                                second: EarObservation) -> Verdict {
        if failure != nil { return .configurationFailed }
        guard first.isAnswered, second.isAnswered else { return .inconclusive }

        let firstPlays = first.heardAnything
        let secondPlays = second.heardAnything
        if !firstPlays && !secondPlays { return .noAudio }
        if firstPlays != secondPlays { return .oneDeviceOnly }

        if first == second { return .sharedStream }

        if scenario.distribution == .perPort, let plan, let snapshot {
            if plan.basis == .singlePort || snapshot.distinctOutputUIDs.count < 2 {
                return .singleEndpoint
            }
            let separable = plan.basis == .channelDescriptions || plan.basis == .evenSplitFallback
            if separable,
               let x = first.exclusiveIdentity, let y = second.exclusiveIdentity, x != y {
                return .independentConfirmed
            }
        }
        return .inconclusive
    }
}
