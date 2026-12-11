import Foundation

/// How a scenario distributes tones A and B over the hardware output channels.
public enum Distribution: String, Codable, Sendable {
    /// Tone A on every channel. Baseline: who hears anything at all?
    case allA
    /// Tone A on channel 0, tone B on channel 1. Tells a mirrored stereo
    /// stream (both headphones hear A-left/B-right) from a split one.
    case leftRight
    /// Tone A on every channel of the first port, tone B on every channel of
    /// the second. The independent-output test.
    case perPort
}

/// The concrete per-hardware-channel assignment for one run.
public struct ChannelPlan: Codable, Equatable, Sendable {
    public enum Basis: String, Codable, Sendable {
        /// Channel ownership came from `AVAudioSessionChannelDescription.owningPortUID`.
        case channelDescriptions
        /// Ports reported no channel list, so channels were split evenly in route order.
        case evenSplitFallback
        /// Only one output port exists; per-port separation is impossible.
        case singlePort
        /// No channels or ports at all.
        case empty
    }

    public var distribution: Distribution
    public var basis: Basis
    /// One entry per hardware output channel, in engine order.
    public var assignments: [SignalIdentity?]
    /// UID of the port each hardware channel is believed to belong to.
    public var channelOwners: [String?]
    /// Port UID → identity, for ports that received a distinct signal.
    public var portIdentities: [String: SignalIdentity]

    public var channelCount: Int { assignments.count }

    /// Builds the plan. Engine output channels are assumed to be the
    /// concatenation of each port's channels in `currentRoute.outputs` order;
    /// the listening test is what verifies that assumption.
    public static func make(distribution: Distribution, outputs: [PortInfo],
                            hardwareChannelCount: Int) -> ChannelPlan {
        let n = max(0, hardwareChannelCount)
        var owners = [String?](repeating: nil, count: n)
        var basis: Basis

        let described = outputs.flatMap { port in port.channels.map { _ in port.uid } }
        if n == 0 || outputs.isEmpty {
            basis = .empty
        } else if outputs.count == 1 {
            basis = .singlePort
            owners = [String?](repeating: outputs[0].uid, count: n)
        } else if described.count == n {
            basis = .channelDescriptions
            owners = described.map { Optional($0) }
        } else {
            basis = .evenSplitFallback
            let per = max(1, n / outputs.count)
            for i in 0..<n {
                owners[i] = outputs[min(i / per, outputs.count - 1)].uid
            }
        }

        var assignments = [SignalIdentity?](repeating: nil, count: n)
        var portIdentities: [String: SignalIdentity] = [:]
        switch distribution {
        case .allA:
            assignments = [SignalIdentity?](repeating: .a, count: n)
        case .leftRight:
            if n >= 1 { assignments[0] = .a }
            if n >= 2 { assignments[1] = .b }
        case .perPort:
            let order = outputs.map(\.uid)
            for i in 0..<n {
                guard let owner = owners[i], let rank = order.firstIndex(of: owner) else { continue }
                switch rank {
                case 0: assignments[i] = .a
                case 1: assignments[i] = .b
                default: assignments[i] = nil
                }
            }
            if basis == .channelDescriptions || basis == .evenSplitFallback {
                if order.count >= 1 { portIdentities[order[0]] = .a }
                if order.count >= 2 { portIdentities[order[1]] = .b }
            } else if basis == .singlePort {
                portIdentities[order[0]] = .a
            }
        }
        return ChannelPlan(distribution: distribution, basis: basis, assignments: assignments,
                           channelOwners: owners, portIdentities: portIdentities)
    }

    /// `kAudioOutputUnitProperty_ChannelMap` for a stereo source whose channel 0
    /// carries tone A and channel 1 carries tone B. Element i is the source
    /// channel for hardware channel i, or -1 for silence.
    public var stereoSourceChannelMap: [Int] {
        assignments.map { identity in
            switch identity {
            case .a: return 0
            case .b: return 1
            case nil: return -1
            }
        }
    }
}
