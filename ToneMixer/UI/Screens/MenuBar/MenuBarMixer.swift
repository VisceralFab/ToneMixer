import SwiftUI

struct MenuBarMixer: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("ToneMixer").font(.headline)
                Spacer()
                MixerPowerButton()
                    .labelStyle(.iconOnly).modifier(GlassAction(prominent: mixer.isPowered))
            }
            Divider()
            SourceSelector(compact: true)
            if mixer.isLocal { LocalMixer(compact: true) }
            Toggle("Bypass effects", isOn: Binding(get: { mixer.bypass }, set: mixer.setBypass))
                .toggleStyle(.switch)
            if !mixer.isLocal {
                MixerSection(title: "Pitch") {
                    VStack(spacing: 14) {
                        PitchControls(compact: true)
                        Divider()
                        ReferenceTuningControls(compact: true).fixedSize(horizontal: false, vertical: true)
                    }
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
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .disabled(mixer.bypass)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 376)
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
