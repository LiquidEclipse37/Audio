import Foundation

/// How the tone generator feeds the output unit.
public enum RenderStrategy: String, Codable, Sendable {
    /// Source node renders one discrete channel per hardware channel.
    case discreteChannels
    /// Source node renders stereo (A, B) and the output unit's channel map
    /// fans it out. This is the path Apple documents for multiroute.
    case channelMap
}

/// Plain-value description of an `AVAudioSession` configuration, so the
/// catalog can be tested and serialized without AVFoundation.
public struct SessionConfig: Codable, Equatable, Sendable {
    /// Raw `AVAudioSession.Category` value, e.g. `AVAudioSessionCategoryPlayback`.
    public var category: String
    /// Raw `AVAudioSession.Mode` value.
    public var mode: String
    public var options: [CategoryOption]
    /// Ask for `maximumOutputNumberOfChannels` before starting.
    public var requestMaximumChannels: Bool

    public init(category: String, mode: String = SessionConfig.modeDefault,
                options: [CategoryOption] = [], requestMaximumChannels: Bool = false) {
        self.category = category
        self.mode = mode
        self.options = options
        self.requestMaximumChannels = requestMaximumChannels
    }

    public static let playback = "AVAudioSessionCategoryPlayback"
    public static let playAndRecord = "AVAudioSessionCategoryPlayAndRecord"
    public static let multiRoute = "AVAudioSessionCategoryMultiRoute"
    public static let modeDefault = "AVAudioSessionModeDefault"
}

/// Subset of `AVAudioSession.CategoryOptions` the probe uses, with Apple's raw values.
public enum CategoryOption: String, Codable, CaseIterable, Sendable {
    case mixWithOthers, allowBluetoothHFP, defaultToSpeaker, allowBluetoothA2DP, allowAirPlay

    public var mask: UInt {
        switch self {
        case .mixWithOthers: return 0x1
        case .allowBluetoothHFP: return 0x4
        case .defaultToSpeaker: return 0x8
        case .allowBluetoothA2DP: return 0x20
        case .allowAirPlay: return 0x40
        }
    }
}

public struct Scenario: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var purpose: String
    /// What the listener must set up before pressing Start.
    public var setup: String
    public var session: SessionConfig
    public var distribution: Distribution
    public var strategy: RenderStrategy

    public init(id: String, title: String, purpose: String, setup: String,
                session: SessionConfig, distribution: Distribution, strategy: RenderStrategy) {
        self.id = id
        self.title = title
        self.purpose = purpose
        self.setup = setup
        self.session = session
        self.distribution = distribution
        self.strategy = strategy
    }
}

public enum ScenarioCatalog {
    static let audioSharingSetup =
        "Connect both headphones with iOS Audio Sharing (Control Center → AirPlay icon → Share Audio). Wear or hold both."
    static let usbPlusBluetoothSetup =
        "Plug wired headphones into USB-C (or a USB-C DAC) and connect one Bluetooth headphone. Do not use Audio Sharing."

    public static let all: [Scenario] = [
        Scenario(
            id: "sharing-baseline",
            title: "Audio Sharing baseline",
            purpose: "Do both headphones receive this app's audio at all under Audio Sharing?",
            setup: audioSharingSetup,
            session: SessionConfig(category: SessionConfig.playback),
            distribution: .allA, strategy: .discreteChannels),
        Scenario(
            id: "sharing-left-right",
            title: "Audio Sharing left/right split",
            purpose: "If both headphones hear A on the left and B on the right, Audio Sharing mirrors one stereo stream.",
            setup: audioSharingSetup,
            session: SessionConfig(category: SessionConfig.playback),
            distribution: .leftRight, strategy: .discreteChannels),
        Scenario(
            id: "sharing-per-port-max-channels",
            title: "Audio Sharing per-port, maximum channels",
            purpose: "Does Audio Sharing expose two output ports or more than two channels to an app?",
            setup: audioSharingSetup,
            session: SessionConfig(category: SessionConfig.playback, requestMaximumChannels: true),
            distribution: .perPort, strategy: .discreteChannels),
        Scenario(
            id: "effectdeck-session-per-port",
            title: "EffectDeck session per-port",
            purpose: "Same as EffectDeck's AudioIO: playAndRecord + defaultToSpeaker + mixWithOthers + allowBluetoothA2DP.",
            setup: audioSharingSetup,
            session: SessionConfig(category: SessionConfig.playAndRecord,
                                   options: [.defaultToSpeaker, .mixWithOthers, .allowBluetoothA2DP],
                                   requestMaximumChannels: true),
            distribution: .perPort, strategy: .discreteChannels),
        Scenario(
            id: "multiroute-sharing-discrete",
            title: "Multiroute with Audio Sharing",
            purpose: "Multiroute disables A2DP. Record which Bluetooth ports (if any) survive and whether they separate.",
            setup: audioSharingSetup,
            session: SessionConfig(category: SessionConfig.multiRoute, options: [.mixWithOthers],
                                   requestMaximumChannels: true),
            distribution: .perPort, strategy: .discreteChannels),
        Scenario(
            id: "multiroute-usb-bt-discrete",
            title: "Multiroute USB-C + Bluetooth (discrete)",
            purpose: "Multiroute per-port with a wired USB-C endpoint and one Bluetooth endpoint.",
            setup: usbPlusBluetoothSetup,
            session: SessionConfig(category: SessionConfig.multiRoute, options: [.mixWithOthers],
                                   requestMaximumChannels: true),
            distribution: .perPort, strategy: .discreteChannels),
        Scenario(
            id: "multiroute-usb-bt-channelmap",
            title: "Multiroute USB-C + Bluetooth (channel map)",
            purpose: "Same as above, through the output unit's channel map as Apple documents for multiroute.",
            setup: usbPlusBluetoothSetup,
            session: SessionConfig(category: SessionConfig.multiRoute, options: [.mixWithOthers],
                                   requestMaximumChannels: true),
            distribution: .perPort, strategy: .channelMap),
        Scenario(
            id: "playback-usb-bt-per-port",
            title: "Playback USB-C + Bluetooth",
            purpose: "Control: plain playback category with the same hardware. Expect a single endpoint.",
            setup: usbPlusBluetoothSetup,
            session: SessionConfig(category: SessionConfig.playback, requestMaximumChannels: true),
            distribution: .perPort, strategy: .discreteChannels),
    ]

    public static func scenario(id: String) -> Scenario? { all.first { $0.id == id } }
}
