import RouteProbeCore
import SwiftUI

@main
struct RouteProbeApp: App {
    @StateObject private var model = ProbeModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
        }
    }
}

extension Heard {
    var label: String {
        switch self {
        case .notAnswered: return "—"
        case .toneA: return "A"
        case .toneB: return "B"
        case .both: return "A+B"
        case .silence: return "Silent"
        }
    }
}

extension Verdict {
    var color: Color {
        switch self {
        case .independentConfirmed: return .green
        case .sharedStream, .singleEndpoint: return .orange
        case .oneDeviceOnly, .noAudio, .configurationFailed: return .red
        case .inconclusive: return .secondary
        }
    }
}
