import SwiftUI
import Swinject

extension WatchConfig {
    struct RootView: BaseView {
        let resolver: Resolver
        @StateObject var state: StateModel

        init(resolver: Resolver) {
            self.resolver = resolver
            _state = StateObject(wrappedValue: StateModel(resolver: resolver))
        }

        var body: some View {
            BGTPForm {
                Section(header: Text("Apple Watch")) {
                    Picker(
                        selection: $state.selectedAwConfig,
                        label: Text("Display on Watch")
                    ) {
                        ForEach(AwConfig.allCases) { v in
                            Text(v.displayName).tag(v)
                        }
                    }
                }

                Toggle("Display Protein & Fat", isOn: $state.displayFatAndProteinOnWatch)

                Toggle("Confirm Bolus Faster", isOn: $state.confirmBolusFaster)

                Section {
                    Toggle("Profile Overrides Button / Temp Targets Button", isOn: $state.profilesOrTempTargets)
                } header: { Text("Display either Overrides or Temp Targets") }

                Section(header: Text("Garmin Watch")) {
                    List {
                        ForEach(state.devices, id: \.id) { device in
                            Text(device.friendlyName)
                        }
                        .onDelete(perform: onDelete)
                    }
                    Text("iAPS Boost Polar · Fenix 7")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let activity = state.polarActivity {
                        LabeledContent("Polar activity received", value: activity.timestamp.formatted(date: .omitted, time: .shortened))
                        LabeledContent("Garmin steps today", value: activity.dailySteps.map { String($0) } ?? "--")
                        LabeledContent("Garmin steps last 60 min (est.)", value: state.polarStepsLastHour.map { String($0) } ?? "--")
                        LabeledContent("Garmin last HR", value: activity.latestHeartRate.map { "\($0) bpm" } ?? "--")
                        if let sample = activity.heartRates.last {
                            LabeledContent("HR measured", value: sample.timestamp.formatted(date: .omitted, time: .shortened))
                        }
                        Text("Garmin activity · display only, not used for dosing")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Waiting for Polar activity")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("Add devices") {
                        state.selectGarminDevices()
                    }
                }
            }
            .task {
                while !Task.isCancelled {
                    state.refreshPolarActivity()
                    do { try await Task.sleep(for: .seconds(10)) } catch { break }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .navigationTitle("Watch Configuration")
            .navigationBarTitleDisplayMode(.automatic)
        }

        private func onDelete(offsets: IndexSet) {
            state.devices.remove(atOffsets: offsets)
            state.deleteGarminDevice()
        }
    }
}
