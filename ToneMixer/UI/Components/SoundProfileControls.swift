import SwiftUI

struct SoundProfileControls: View {
    var faderHeight: CGFloat = 74
    @Environment(MixerManager.self) private var mixer
    @State private var showingSave = false
    @State private var profileName = ""
    var compact = false

    private enum ProfileChoice: Hashable {
        case builtIn(SoundProfile), saved(UUID), custom
    }

    private var selectedProfile: ProfileChoice {
        if let id = mixer.settings.savedProfileID, mixer.savedProfiles.contains(where: { $0.id == id }) {
            return .saved(id)
        }
        return mixer.settings.customGains == nil ? .builtIn(mixer.settings.profile) : .custom
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Profile", selection: Binding(get: { selectedProfile }, set: select)) {
                    if selectedProfile == .custom { Text("Custom").tag(ProfileChoice.custom) }
                    ForEach(SoundProfile.allCases) { profile in Text(profile.title).tag(ProfileChoice.builtIn(profile)) }
                    if !mixer.savedProfiles.isEmpty {
                        Section("Saved Profiles") {
                            ForEach(mixer.savedProfiles) { profile in
                                Text(profile.name).tag(ProfileChoice.saved(profile.id))
                            }
                        }
                    }
                }
                .pickerStyle(.menu)
                Spacer(minLength: 4)
                if !compact {
                    Button("Save Profile…") {
                        profileName = ""
                        showingSave = true
                    }
                } else if mixer.settings.customGains == nil {
                    Text(mixer.settings.profile.subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }

            ProfileCurve(gains: mixer.settings.effectiveGains)
            if compact {
                HStack {
                    Text("31.5 Hz")
                    Spacer()
                    Text("16 kHz")
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 4) {
                    ForEach(SoundProfile.frequencies.indices, id: \.self) { index in
                        band(at: index)
                    }
                }
            }
            HStack(spacing: 10) {
                Slider(value: Binding(get: { mixer.settings.intensity }, set: mixer.setIntensity), in: 0...1) {
                    Text("Intensity")
                }
                Text(mixer.settings.intensity, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.monospacedDigit()).frame(width: 38, alignment: .trailing)
            }
            .disabled(mixer.settings.bandGains.allSatisfy { $0 == 0 })
        }
        .disabled(mixer.bypass)
        .sheet(isPresented: $showingSave) { saveProfileSheet }
    }

    private func select(_ choice: ProfileChoice) {
        switch choice {
        case .builtIn(let profile): mixer.setProfile(profile)
        case .saved(let id):
            if let profile = mixer.savedProfiles.first(where: { $0.id == id }) { mixer.applyProfile(profile) }
        case .custom: break
        }
    }

    private var saveProfileSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save Sound Profile").font(.headline)
            TextField("Profile name", text: $profileName, prompt: Text("e.g. Studio headphones"))
                .onSubmit(saveProfile)
            if !profileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !mixer.profileNameIsAvailable(profileName) {
                Text("A profile with this name already exists.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { showingSave = false }.keyboardShortcut(.cancelAction)
                Button("Save", action: saveProfile)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!mixer.profileNameIsAvailable(profileName))
            }
        }
        .padding(20)
        .frame(width: 350)
    }

    private func saveProfile() {
        guard mixer.profileNameIsAvailable(profileName) else { return }
        mixer.saveProfile(named: profileName)
        showingSave = false
    }

    private func band(at index: Int) -> some View {
        let frequency = SoundProfile.frequencies[index]
        let label = frequency >= 1000 ? "\((frequency / 1000).formatted()) kilohertz" : "\(frequency.formatted()) hertz"
        let limits = SoundProfile.gainLimits
        return VStack(spacing: 5) {
            Text(mixer.settings.bandGains[index], format: .number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            NativeAudioSlider(
                value: Binding(
                    get: { Double(mixer.settings.bandGains[index]) },
                    set: { mixer.setBandGain(($0 * 2).rounded() / 2, at: index) }
                ),
                range: Double(limits.lowerBound)...Double(limits.upperBound),
                label: "Gain in decibels at \(label)",
                tickCount: 3,
                vertical: true
            )
            .frame(width: 25, height: faderHeight)
            Text(SoundProfile.bandTitles[index]).font(.caption.monospacedDigit())
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }
}
