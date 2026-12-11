import Foundation

/// The two signals the probe sends. They differ in pitch *and* rhythm so a
/// listener can tell them apart even through heavy EQ or a bass-only driver.
public enum SignalIdentity: String, Codable, CaseIterable, Sendable {
    /// Low tone, one long beep per cycle.
    case a
    /// High tone, three short beeps per cycle.
    case b

    public var frequency: Double {
        switch self {
        case .a: return 330
        case .b: return 1320
        }
    }

    public var beepsPerCycle: Int {
        switch self {
        case .a: return 1
        case .b: return 3
        }
    }

    public var beepDuration: Double {
        switch self {
        case .a: return 0.6
        case .b: return 0.12
        }
    }

    public var displayName: String {
        switch self {
        case .a: return "Tone A (low, one long beep)"
        case .b: return "Tone B (high, three short beeps)"
        }
    }
}

/// Deterministic, allocation-free test-signal generator. The value at a sample
/// index depends only on the index, so the render callback can resume anywhere.
public struct ProbeSignal: Sendable {
    public static let cycleDuration: Double = 1.5
    public static let beepSpacing: Double = 0.22
    public static let rampDuration: Double = 0.008

    public var sampleRate: Double
    /// Linear peak amplitude. Default is -18 dBFS.
    public var amplitude: Float

    public init(sampleRate: Double, amplitude: Float = 0.125892541) {
        precondition(sampleRate > 0)
        self.sampleRate = sampleRate
        self.amplitude = amplitude
    }

    @inline(__always)
    public func sample(at index: Int64, identity: SignalIdentity) -> Float {
        let t = Double(index) / sampleRate
        let inCycle = t.truncatingRemainder(dividingBy: Self.cycleDuration)
        let env = envelope(timeInCycle: inCycle, identity: identity)
        if env == 0 { return 0 }
        let phase = 2 * Double.pi * identity.frequency * t
        return amplitude * Float(env * sin(phase))
    }

    /// Writes `frames` samples starting at `startIndex`. `nil` writes silence.
    public func render(into buffer: UnsafeMutablePointer<Float>, frames: Int,
                       startIndex: Int64, identity: SignalIdentity?) {
        guard let identity else {
            buffer.update(repeating: 0, count: frames)
            return
        }
        for i in 0..<frames {
            buffer[i] = sample(at: startIndex + Int64(i), identity: identity)
        }
    }

    func envelope(timeInCycle t: Double, identity: SignalIdentity) -> Double {
        let ramp = Self.rampDuration
        for beep in 0..<identity.beepsPerCycle {
            let start = Double(beep) * Self.beepSpacing
            let local = t - start
            guard local >= 0, local < identity.beepDuration else { continue }
            if local < ramp { return 0.5 - 0.5 * cos(Double.pi * local / ramp) }
            let tail = identity.beepDuration - local
            if tail < ramp { return 0.5 - 0.5 * cos(Double.pi * tail / ramp) }
            return 1
        }
        return 0
    }
}
