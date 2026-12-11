import AVFoundation
import AudioToolbox
import RouteProbeCore

/// Plays tone A / tone B on the hardware channels a `ChannelPlan` assigns.
final class ToneEngine {
    private final class RenderPosition {
        var frame: Int64 = 0
    }

    /// Recreated per run so a category change cannot leave a stale I/O format behind.
    private var engine = AVAudioEngine()
    private var source: AVAudioSourceNode?

    struct Started {
        var hardwareChannels: Int
        var sampleRate: Double
        /// Channel map read back from the output unit (channel-map strategy only).
        var appliedChannelMap: [Int]?
    }

    /// Call after the session is active. The plan's channel count should equal
    /// the hardware channel count; the caller builds it from the same snapshot.
    func start(plan: ChannelPlan, strategy: RenderStrategy) throws -> Started {
        stop()
        engine = AVAudioEngine()
        let output = engine.outputNode
        let hw = output.outputFormat(forBus: 0)
        let channels = Int(hw.channelCount)
        let signal = ProbeSignal(sampleRate: hw.sampleRate)
        let position = RenderPosition()

        let sourceChannels: Int
        let assignments: [SignalIdentity?]
        switch strategy {
        case .discreteChannels:
            sourceChannels = channels
            assignments = plan.assignments
        case .channelMap:
            sourceChannels = 2
            assignments = [.a, .b]
        }

        guard let format = Self.format(sampleRate: hw.sampleRate, channels: sourceChannels) else {
            throw NSError(domain: "RouteProbe", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No format for \(sourceChannels) channels"])
        }

        let node = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            let frames = Int(frameCount)
            for (index, buffer) in buffers.enumerated() {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let identity = index < assignments.count ? assignments[index] : nil
                signal.render(into: data, frames: frames, startIndex: position.frame, identity: identity)
            }
            position.frame += Int64(frames)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: output, format: format)
        source = node

        var applied: [Int]?
        if strategy == .channelMap {
            output.auAudioUnit.channelMap = plan.stereoSourceChannelMap.map { NSNumber(value: $0) }
            applied = output.auAudioUnit.channelMap?.map(\.intValue)
        }

        engine.prepare()
        try engine.start()
        return Started(hardwareChannels: channels, sampleRate: hw.sampleRate, appliedChannelMap: applied)
    }

    func stop() {
        if engine.isRunning { engine.stop() }
        if let source {
            engine.disconnectNodeOutput(source)
            engine.detach(source)
        }
        source = nil
        engine.outputNode.auAudioUnit.channelMap = nil
        engine.reset()
    }

    var isRunning: Bool { engine.isRunning }

    private static func format(sampleRate: Double, channels: Int) -> AVAudioFormat? {
        if channels <= 2 {
            return AVAudioFormat(standardFormatWithSampleRate: sampleRate,
                                 channels: AVAudioChannelCount(max(1, channels)))
        }
        guard let layout = AVAudioChannelLayout(
            layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | AudioChannelLayoutTag(channels)) else {
            return nil
        }
        return AVAudioFormat(standardFormatWithSampleRate: sampleRate, channelLayout: layout)
    }
}
