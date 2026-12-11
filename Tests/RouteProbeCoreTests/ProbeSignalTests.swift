import XCTest
@testable import RouteProbeCore

final class ProbeSignalTests: XCTestCase {
    private func goertzelPower(_ x: [Float], frequency: Double, sampleRate: Double) -> Double {
        let k = 2 * cos(2 * Double.pi * frequency / sampleRate)
        var s1 = 0.0, s2 = 0.0
        for v in x {
            let s0 = Double(v) + k * s1 - s2
            s2 = s1
            s1 = s0
        }
        return (s1 * s1 + s2 * s2 - k * s1 * s2) / Double(x.count * x.count)
    }

    private func render(_ identity: SignalIdentity, sampleRate: Double, seconds: Double,
                        start: Int64 = 0) -> [Float] {
        let n = Int(sampleRate * seconds)
        var out = [Float](repeating: 0, count: n)
        out.withUnsafeMutableBufferPointer {
            ProbeSignal(sampleRate: sampleRate).render(into: $0.baseAddress!, frames: n,
                                                       startIndex: start, identity: identity)
        }
        return out
    }

    func testDominantFrequencyMatchesIdentity() {
        for sr in [44100.0, 48000.0, 96000.0] {
            for id in SignalIdentity.allCases {
                let other: SignalIdentity = id == .a ? .b : .a
                let x = render(id, sampleRate: sr, seconds: ProbeSignal.cycleDuration)
                let own = goertzelPower(x, frequency: id.frequency, sampleRate: sr)
                let foreign = goertzelPower(x, frequency: other.frequency, sampleRate: sr)
                XCTAssertGreaterThan(own, foreign * 1000, "\(id) at \(sr)")
            }
        }
    }

    func testBeepCountPerCycle() {
        let sr = 48000.0
        for id in SignalIdentity.allCases {
            let x = render(id, sampleRate: sr, seconds: ProbeSignal.cycleDuration)
            // Envelope from a 2 ms moving peak; a gap is any 10 ms run below 1% of peak.
            let window = Int(0.002 * sr)
            let gap = Int(0.010 * sr)
            let threshold = ProbeSignal(sampleRate: sr).amplitude * 0.01
            var beeps = 0
            var quiet = gap
            var i = 0
            while i < x.count {
                let end = min(i + window, x.count)
                let loud = x[i..<end].contains { abs($0) > threshold }
                if loud {
                    if quiet >= gap { beeps += 1 }
                    quiet = 0
                } else {
                    quiet += end - i
                }
                i = end
            }
            XCTAssertEqual(beeps, id.beepsPerCycle, "\(id)")
        }
    }

    func testPeakNeverExceedsAmplitude() {
        let x = render(.b, sampleRate: 44100, seconds: 3)
        let peak = x.map(abs).max() ?? 0
        let amp = ProbeSignal(sampleRate: 44100).amplitude
        XCTAssertLessThanOrEqual(peak, amp + 1e-6)
        XCTAssertGreaterThan(peak, amp * 0.99)
    }

    func testRampsAreClickFree() {
        let sr = 48000.0
        let amp = Double(ProbeSignal(sampleRate: sr).amplitude)
        for id in SignalIdentity.allCases {
            let x = render(id, sampleRate: sr, seconds: ProbeSignal.cycleDuration * 2)
            let maxCarrierStep = amp * 2 * Double.pi * id.frequency / sr
            for i in 1..<x.count {
                XCTAssertLessThanOrEqual(Double(abs(x[i] - x[i - 1])), maxCarrierStep * 1.2,
                                         "\(id) step at \(i)")
            }
        }
    }

    func testRenderIsResumableAtAnyIndex() {
        let sr = 48000.0
        let whole = render(.a, sampleRate: sr, seconds: 1)
        let tail = render(.a, sampleRate: sr, seconds: 0.5, start: 24000)
        XCTAssertEqual(Array(whole[24000..<48000]), tail)
    }

    func testNilIdentityRendersSilence() {
        var x = [Float](repeating: 1, count: 256)
        x.withUnsafeMutableBufferPointer {
            ProbeSignal(sampleRate: 48000).render(into: $0.baseAddress!, frames: 256,
                                                  startIndex: 0, identity: nil)
        }
        XCTAssertTrue(x.allSatisfy { $0 == 0 })
    }
}
