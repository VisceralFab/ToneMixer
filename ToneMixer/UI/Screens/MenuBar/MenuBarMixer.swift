import SwiftUI

struct MenuBarMixer: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ToneMixer").font(.headline)
                Spacer()
                MixerPowerButton()
                    .labelStyle(.iconOnly).modifier(GlassAction(prominent: mixer.isPowered))
            }
            SourceSelector(compact: true)
            Toggle("Bypass effects", isOn: Binding(get: { mixer.bypass }, set: mixer.setBypass))
                .toggleStyle(.switch)
            MixerSection(title: "Pitch") {
                VStack(spacing: 12) {
                    PitchControls(compact: true)
                    ReferenceTuningControls()
                }
            }
            MixerSection(title: "Mixer preset") {
                Picker("Preset", selection: Binding(
                    get: { profileSelection },
                    set: { selectProfile($0) }
                )) {
                    if profileSelection == "custom" { Text("Custom").tag("custom") }
                    ForEach(SoundProfile.allCases) { profile in
                        Text(profile.title).tag(profile.rawValue)
                    }
                    if !mixer.savedProfiles.isEmpty {
                        Section("Saved Profiles") {
                            ForEach(mixer.savedProfiles) { profile in
                                Text(profile.name).tag("saved:\(profile.id.uuidString)")
                            }
                        }
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .disabled(mixer.bypass)
            }
        }
        .padding(14)
        .frame(width: 340)
    }

    private var profileSelection: String {
        if let id = mixer.settings.savedProfileID, mixer.savedProfiles.contains(where: { $0.id == id }) {
            return "saved:\(id.uuidString)"
        }
        return mixer.settings.customGains == nil ? mixer.settings.profile.rawValue : "custom"
    }

    private func selectProfile(_ selection: String) {
        if selection.hasPrefix("saved:"),
           let id = UUID(uuidString: String(selection.dropFirst("saved:".count))),
           let profile = mixer.savedProfiles.first(where: { $0.id == id }) {
            mixer.applyProfile(profile)
        } else if let profile = SoundProfile(rawValue: selection) {
            mixer.setProfile(profile)
        }
    }
}
