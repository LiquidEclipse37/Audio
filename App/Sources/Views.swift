import RouteProbeCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: ProbeModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Headphone 1", text: $model.devices.first)
                    TextField("Headphone 2", text: $model.devices.second)
                } header: {
                    Text("Headphones under test")
                } footer: {
                    Text("Use Control Center to connect devices or start Audio Sharing. The probe deliberately has no in-app route picker; EffectDeck found that AVRoutePickerView pulls the app into the shared output context.")
                }

                Section("Current route") {
                    RouteSummary(snapshot: model.liveRoute)
                    Button("Refresh") { model.refreshRoute() }
                }

                Section("Scenarios") {
                    ForEach(ScenarioCatalog.all) { scenario in
                        NavigationLink {
                            ScenarioView(scenario: scenario)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(scenario.title)
                                if let run = model.latestRun(for: scenario) {
                                    Text(run.verdict.summary).font(.caption).foregroundStyle(run.verdict.color)
                                }
                            }
                        }
                    }
                }

                Section {
                    NavigationLink("Report and export") { ReportView() }
                }
            }
            .navigationTitle("Route Probe")
        }
    }
}

struct RouteSummary: View {
    let snapshot: RouteSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if snapshot.outputs.isEmpty {
                Text("No outputs").foregroundStyle(.secondary)
            }
            ForEach(Array(snapshot.outputs.enumerated()), id: \.offset) { _, port in
                VStack(alignment: .leading, spacing: 1) {
                    Text(port.portName).font(.body.weight(.semibold))
                    Text("\(port.portType) · \(port.channels.count) ch\(snapshot.airPodsModelHint(for: port).map { " · \($0)" } ?? "")")
                        .font(.caption)
                    Text(port.uid).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }
            }
            Text("\(Int(snapshot.sampleRate)) Hz · \(snapshot.outputNumberOfChannels)/\(snapshot.maximumOutputNumberOfChannels) ch · buffer \(ms(snapshot.ioBufferDuration)) · latency \(ms(snapshot.outputLatency))")
                .font(.caption).foregroundStyle(.secondary)
            Text(snapshot.category.replacingOccurrences(of: "AVAudioSessionCategory", with: ""))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func ms(_ seconds: Double) -> String { String(format: "%.1f ms", seconds * 1000) }
}

struct ScenarioView: View {
    @EnvironmentObject private var model: ProbeModel
    let scenario: Scenario

    var body: some View {
        List {
            Section("Purpose") { Text(scenario.purpose) }
            Section("Setup") { Text(scenario.setup) }
            Section {
                HStack {
                    ForEach(SignalIdentity.allCases, id: \.self) { id in
                        Text(id.displayName).font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if let run = model.latestRun(for: scenario), model.isActive(run) {
                    Button("Stop", role: .destructive) { model.stop() }
                } else {
                    Button("Start") { model.start(scenario) }
                }
                if let info = model.lastStartInfo, let run = model.latestRun(for: scenario), model.isActive(run) {
                    Text(info).font(.caption.monospaced())
                }
            }

            if let run = model.latestRun(for: scenario) {
                RunEditor(run: run)
            }
        }
        .navigationTitle(scenario.title)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { model.stop() }
    }
}

struct RunEditor: View {
    @EnvironmentObject private var model: ProbeModel
    let run: ScenarioRun

    var body: some View {
        Section("Verdict") {
            Text(run.verdict.summary).foregroundStyle(run.verdict.color).font(.headline)
            if let failure = run.failure { Text(failure).font(.caption.monospaced()) }
        }
        if let snapshot = run.snapshot {
            Section("Route during run") { RouteSummary(snapshot: snapshot) }
        }
        if let plan = run.plan {
            Section("Channel plan (\(plan.basis.rawValue))") {
                ForEach(Array(plan.assignments.enumerated()), id: \.offset) { index, identity in
                    HStack {
                        Text("ch \(index)").monospaced()
                        Spacer()
                        Text(identity.map { "Tone \($0.rawValue.uppercased())" } ?? "silent")
                        Text(plan.channelOwners[index] ?? "?").font(.caption2).foregroundStyle(.secondary)
                            .lineLimit(1).frame(maxWidth: 140, alignment: .trailing)
                    }
                }
            }
        }
        Section("What did you hear?") {
            ObservationRow(title: model.devices.first, observation: binding(\.first))
            ObservationRow(title: model.devices.second, observation: binding(\.second))
            TextField("Notes", text: binding(\.notes), axis: .vertical)
        }
        if !run.events.isEmpty {
            Section("Events") {
                ForEach(Array(run.events.enumerated()), id: \.offset) { _, event in
                    Text(event).font(.caption2.monospaced())
                }
            }
        }
    }

    private func binding<T>(_ path: WritableKeyPath<ScenarioRun, T>) -> Binding<T> {
        Binding(get: { run[keyPath: path] },
                set: { value in
                    var copy = run
                    copy[keyPath: path] = value
                    model.update(copy)
                })
    }
}

struct ObservationRow: View {
    let title: String
    @Binding var observation: EarObservation

    var body: some View {
        VStack(alignment: .leading) {
            Text(title).font(.subheadline.weight(.semibold))
            earPicker("Left", $observation.left)
            earPicker("Right", $observation.right)
        }
    }

    private func earPicker(_ ear: String, _ value: Binding<Heard>) -> some View {
        HStack {
            Text(ear).frame(width: 44, alignment: .leading).font(.caption)
            Picker(ear, selection: value) {
                ForEach(Heard.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }
}

struct ReportView: View {
    @EnvironmentObject private var model: ProbeModel
    @State private var files: [URL] = []
    @State private var exportError: String?
    @State private var confirmClear = false

    var body: some View {
        let report = model.report()
        List {
            Section("Conclusion") {
                Text(report.conclusion.rawValue).font(.headline)
                Text(explanation(report.conclusion)).font(.caption)
            }
            Section("Runs") {
                ForEach(report.runs) { run in
                    VStack(alignment: .leading) {
                        Text(run.scenario.title)
                        Text(run.verdict.summary).font(.caption).foregroundStyle(run.verdict.color)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { model.delete(run) } }
                }
            }
            Section {
                Button("Prepare export") {
                    do { files = try model.exportFiles(); exportError = nil }
                    catch { exportError = error.localizedDescription }
                }
                if !files.isEmpty {
                    ShareLink("Share JSON + Markdown", items: files)
                }
                if let exportError { Text(exportError).foregroundStyle(.red) }
                Button("Clear all runs", role: .destructive) { confirmClear = true }
            }
        }
        .navigationTitle("Report")
        .confirmationDialog("Delete every recorded run?", isPresented: $confirmClear) {
            Button("Delete all", role: .destructive) { model.clearRuns(); files = [] }
        }
    }

    private func explanation(_ conclusion: ProbeReport.Conclusion) -> String {
        switch conclusion {
        case .independentMusicQuality:
            return "At least one configuration delivered different signals to the two headphones over music-quality links. A per-headphone DSP chain is worth building on that route."
        case .independentDegraded:
            return "Different signals reached the two headphones, but a Bluetooth link fell back to HFP. Not usable for music."
        case .sharedOnly:
            return "Every configuration that reached both headphones delivered one mirrored stream. Only shared DSP is possible with these routes."
        case .notEnoughData:
            return "Run the scenarios and answer every ear for both headphones."
        }
    }
}
