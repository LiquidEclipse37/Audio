import Foundation

/// One channel of an output port, as reported by `AVAudioSessionChannelDescription`.
public struct ChannelInfo: Codable, Equatable, Sendable {
    public var name: String
    /// 1-based index within the owning port, as AVFoundation reports it.
    public var channelNumber: Int
    public var owningPortUID: String
    /// Raw `AudioChannelLabel`.
    public var label: UInt32

    public init(name: String, channelNumber: Int, owningPortUID: String, label: UInt32) {
        self.name = name
        self.channelNumber = channelNumber
        self.owningPortUID = owningPortUID
        self.label = label
    }
}

/// One output port of `AVAudioSession.currentRoute`.
public struct PortInfo: Codable, Equatable, Sendable {
    /// Raw `AVAudioSession.Port` value, e.g. `BluetoothA2DPOutput`.
    public var portType: String
    public var portName: String
    public var uid: String
    public var channels: [ChannelInfo]

    public init(portType: String, portName: String, uid: String, channels: [ChannelInfo]) {
        self.portType = portType
        self.portName = portName
        self.uid = uid
        self.channels = channels
    }

    public var kind: PortKind { PortKind(rawPortType: portType) }
}

public enum PortKind: String, Codable, Sendable {
    case bluetoothA2DP, bluetoothLE, bluetoothHFP, usb, wiredHeadphones, builtInSpeaker
    case builtInReceiver, airPlay, hdmi, lineOut, carAudio, other

    public init(rawPortType: String) {
        switch rawPortType {
        case "BluetoothA2DPOutput": self = .bluetoothA2DP
        case "BluetoothLE": self = .bluetoothLE
        case "BluetoothHFP": self = .bluetoothHFP
        case "USBAudio": self = .usb
        case "Headphones": self = .wiredHeadphones
        case "Speaker": self = .builtInSpeaker
        case "Receiver": self = .builtInReceiver
        case "AirPlay": self = .airPlay
        case "HDMIOutput": self = .hdmi
        case "LineOut": self = .lineOut
        case "CarAudio": self = .carAudio
        default: self = .other
        }
    }

    public var isBluetooth: Bool {
        self == .bluetoothA2DP || self == .bluetoothLE || self == .bluetoothHFP
    }

    /// HFP is narrowband/mono; anything else Bluetooth is acceptable for music.
    public var isMusicQualityBluetooth: Bool {
        self == .bluetoothA2DP || self == .bluetoothLE
    }
}

/// Everything the probe records about the session right after a scenario is applied.
public struct RouteSnapshot: Codable, Equatable, Sendable {
    public var capturedAt: Date
    public var category: String
    public var mode: String
    public var categoryOptions: UInt
    public var outputs: [PortInfo]
    public var sampleRate: Double
    public var ioBufferDuration: Double
    public var outputLatency: Double
    public var outputNumberOfChannels: Int
    public var maximumOutputNumberOfChannels: Int
    /// Raw `AVAudioSession.RouteSharingPolicy`.
    public var routeSharingPolicy: UInt

    public init(capturedAt: Date, category: String, mode: String, categoryOptions: UInt,
                outputs: [PortInfo], sampleRate: Double, ioBufferDuration: Double,
                outputLatency: Double, outputNumberOfChannels: Int,
                maximumOutputNumberOfChannels: Int, routeSharingPolicy: UInt) {
        self.capturedAt = capturedAt
        self.category = category
        self.mode = mode
        self.categoryOptions = categoryOptions
        self.outputs = outputs
        self.sampleRate = sampleRate
        self.ioBufferDuration = ioBufferDuration
        self.outputLatency = outputLatency
        self.outputNumberOfChannels = outputNumberOfChannels
        self.maximumOutputNumberOfChannels = maximumOutputNumberOfChannels
        self.routeSharingPolicy = routeSharingPolicy
    }

    public var distinctOutputUIDs: Set<String> { Set(outputs.map(\.uid)) }

    /// Port-name substrings that identify the two headphones this project targets.
    public func airPodsModelHint(for port: PortInfo) -> String? {
        let name = port.portName.lowercased()
        if name.contains("airpods max") { return "AirPods Max" }
        if name.contains("airpods pro") { return "AirPods Pro" }
        if name.contains("airpods") { return "AirPods" }
        return nil
    }
}
