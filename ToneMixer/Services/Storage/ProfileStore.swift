import Foundation

/// Each source remembers its own settings. Nothing is sent outside the Mac.
@MainActor
final class ProfileStore {
    private let defaults: UserDefaults
    private let key = "tone.sourceProfiles.v1"
    private let presetsKey = "tone.savedSoundProfiles.v1"
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    func load() -> [String: MixSettings] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: MixSettings].self, from: data) else { return [:] }
        return decoded.mapValues { $0.validated() }
    }
    func save(_ profiles: [String: MixSettings]) {
        if let data = try? JSONEncoder().encode(profiles) { defaults.set(data, forKey: key) }
    }

    func loadPresets() -> [SavedSoundProfile] {
        guard let data = defaults.data(forKey: presetsKey),
              let presets = try? JSONDecoder().decode([SavedSoundProfile].self, from: data) else { return [] }
        return presets
    }

    func savePresets(_ presets: [SavedSoundProfile]) {
        if let data = try? JSONEncoder().encode(presets) { defaults.set(data, forKey: presetsKey) }
    }
}
