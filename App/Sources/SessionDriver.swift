import AVFoundation
import RouteProbeCore

/// The only place that touches `AVAudioSession`.
enum SessionDriver {
    static func apply(_ config: SessionConfig) throws {
        let session = AVAudioSession.sharedInstance()
        let mask = config.options.reduce(UInt(0)) { $0 | $1.mask }
        try session.setCategory(AVAudioSession.Category(rawValue: config.category),
                                mode: AVAudioSession.Mode(rawValue: config.mode),
                                options: AVAudioSession.CategoryOptions(rawValue: mask))
        try session.setPreferredSampleRate(48000)
        try session.setActive(true)
        if config.requestMaximumChannels {
            // Must follow setActive; the maximum is only meaningful for the active route.
            let maximum = session.maximumOutputNumberOfChannels
            if maximum > session.outputNumberOfChannels {
                try session.setPreferredOutputNumberOfChannels(maximum)
            }
        }
    }

    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    static func snapshot() -> RouteSnapshot {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs.map { port in
            PortInfo(portType: port.portType.rawValue, portName: port.portName, uid: port.uid,
                     channels: (port.channels ?? []).map {
                         ChannelInfo(name: $0.channelName, channelNumber: $0.channelNumber,
                                     owningPortUID: $0.owningPortUID, label: $0.channelLabel)
                     })
        }
        return RouteSnapshot(capturedAt: Date(),
                             category: session.category.rawValue,
                             mode: session.mode.rawValue,
                             categoryOptions: session.categoryOptions.rawValue,
                             outputs: outputs,
                             sampleRate: session.sampleRate,
                             ioBufferDuration: session.ioBufferDuration,
                             outputLatency: session.outputLatency,
                             outputNumberOfChannels: session.outputNumberOfChannels,
                             maximumOutputNumberOfChannels: session.maximumOutputNumberOfChannels,
                             routeSharingPolicy: session.routeSharingPolicy.rawValue)
    }

    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code) (\(fourCC(ns.code))): \(ns.localizedDescription)"
    }

    /// AVAudioSession errors are four-character codes such as '!pla' or '!cat'.
    static func fourCC(_ code: Int) -> String {
        let v = UInt32(truncatingIfNeeded: code)
        let bytes = [24, 16, 8, 0].map { UInt8((v >> UInt32($0)) & 0xFF) }
        guard bytes.allSatisfy({ $0 >= 0x20 && $0 < 0x7F }) else { return "\(code)" }
        return "'" + String(decoding: bytes, as: UTF8.self) + "'"
    }
}
