import SwiftUI
import Observation
import AppKit
import CoreAudio

/// Single state shared by the main window and menu-bar panel.
@MainActor @Observable
final class MixerManager {
    private(set) var sources: [AudioSource] = []
    private(set) var selectedID = AudioSource.desktop.id
    private(set) var selectedName = AudioSource.desktop.name
    private(set) var localURL: URL?
    private(set) var isRunning = false
    private(set) var isStarting = false
    private(set) var waitingForSource = false
    private(set) var bypass = false
    private(set) var peak: Float = 0
    private(set) var received: UInt64 = 0
    private(set) var dropped: UInt64 = 0
    private(set) var underruns: UInt64 = 0
    private(set) var dspLatency: Double = 0
    private(set) var sampleRate: Double = 0
    private(set) var message: String?
    private(set) var discoveryError: String?
    private(set) var savedProfiles: [SavedSoundProfile] = []
    private(set) var settings = MixSettings() {
        didSet {
            profiles[selectedID] = settings.validated()
            store.save(profiles)
            if isRunning { audio.apply(settings, local: isLocal, bypass: bypass) }
        }
    }
    @ObservationIgnored private let store: ProfileStore
    @ObservationIgnored private let audio = LiveAudioService()
    @ObservationIgnored private var profiles: [String: MixSettings] = [:]
    @ObservationIgnored private var monitor: Timer?
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private var session = UUID()
    @ObservationIgnored private var activeProcesses: [AudioObjectID] = []
    @ObservationIgnored private var hasReceivedSignal = false
    @ObservationIgnored private var expectedSignalSince: Date?

    init(store: ProfileStore = ProfileStore()) {
        self.store = store
        self.profiles = store.load()
        self.settings = profiles[AudioSource.desktop.id] ?? MixSettings()
        self.savedProfiles = store.loadPresets()
    }
    var isLocal: Bool { selectedID == AudioSource.local.id }
    var isDesktop: Bool { selectedID == AudioSource.desktop.id }
    var isPowered: Bool { isRunning || isStarting || waitingForSource }
    var waveform: [Float] { audio.waveform }
    var selectedSource: AudioSource? {
        if isDesktop { return .desktop }
        if isLocal { return .local }
        return sources.first { $0.id == selectedID }
    }
    var canStart: Bool {
        guard !isStarting else { return false }
        if isLocal { return localURL != nil }
        if isDesktop { return true }
        return selectedSource != nil
    }
    var statusText: String {
        if isStarting { return "Connecting…" }
        if waitingForSource { return "Waiting for audio from \(selectedName)" }
        if !isRunning {
            if !isLocal && !isDesktop && !canStart { return "Play audio in \(selectedName) to connect." }
            return "Effects off"
        }
        if isLocal { return "Playing local audio" }
        if received == 0 { return "Waiting for audio" }
        if peak < 0.001 { return "Connected · no signal" }
        return bypass ? "A/B · dry signal" : "Processing audio"
    }
    func startMonitoring() {
        guard monitor == nil else { return }
        refresh()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        monitor = timer
    }
    func refresh() {
        do {
            sources = try SourceDiscovery.scan(keeping: selectedID)
            discoveryError = nil
        } catch { discoveryError = error.localizedDescription }
        if waitingForSource, let source = selectedSource, !source.processIDs.isEmpty {
            connect(source)
            return
        }
        guard isRunning, !isStarting else { return }
        peak = audio.peak; received = audio.received; dropped = audio.dropped
        if peak > 0.001 { hasReceivedSignal = true }
        underruns = audio.underruns; dspLatency = audio.reportedLatency
        sampleRate = audio.sampleRate
        if !audio.running { stop(); message = "Audio engine stopped. Start again to restore processing."; return }
        if let old = audio.outputID, (try? HALProperties.defaultOutput()) != old {
            stop(); message = "Output device changed. Start again for the new device."; return
        }
        if !isLocal, let output = audio.outputID,
           let current = try? HALProperties.read(output, kAudioDevicePropertyNominalSampleRate, initial: Float64(0)),
           abs(current - audio.sampleRate) > 1 {
            stop(); message = "Sample rate changed. Start again."; return
        }
        if !isDesktop && !isLocal && discoveryError == nil && selectedSource?.processIDs != activeProcesses {
            let currentBypass = bypass
            stop()
            if let source = selectedSource {
                bypass = currentBypass
                connect(source)
            }
            return
        }
        if !isLocal && audio.invalid > 0 {
            stop(); message = "Unexpected audio layout. Original audio restored. Try built-in speakers or wired stereo headphones."; return
        }
        // A paused browser can register for playback before producing audio.
        let sourceLikelyPlaying = isDesktop ? sources.contains(where: { $0.active }) : (selectedSource?.active ?? false)
        if !isLocal && sourceLikelyPlaying && !hasReceivedSignal {
            let now = Date()
            let since = expectedSignalSince ?? now
            expectedSignalSince = since
            if received == 0 && now.timeIntervalSince(since) > 5 {
                stop(); message = "No capture buffers received. Check System Audio Recording permission and try again."; return
            }
            if now.timeIntervalSince(since) > 10 {
                stop(); message = "No audible signal from the selected source. Check recording permission, start a non-protected track and try again."; return
            }
        } else {
            expectedSignalSince = nil
        }
    }
    func select(_ source: AudioSource) {
        guard !isStarting, source.id != selectedID else { return }
        let keepEffectsOn = isPowered && !isLocal && !source.isLocal
        stop(); message = nil
        selectedID = source.id; selectedName = source.name
        settings = profiles[source.id] ?? MixSettings()
        if keepEffectsOn { start() }
    }
    func chooseFile(_ url: URL) {
        guard !isStarting else { return }
        stop(); localURL = url
        select(.local)
        message = nil
    }
    func showError(_ text: String) { message = text }
    func setPitch(_ cents: Double) { settings.pitch = PitchMath.clamp(cents) }
    func setProfile(_ profile: SoundProfile) {
        var updated = settings
        updated.profile = profile
        updated.customGains = nil
        updated.savedProfileID = nil
        settings = updated
    }
    func setBandGain(_ gain: Double, at index: Int) {
        var gains = settings.bandGains
        guard gains.indices.contains(index), gain.isFinite else { return }
        let limits = SoundProfile.gainLimits
        gains[index] = min(limits.upperBound, max(limits.lowerBound, Float(gain)))
        var updated = settings
        updated.customGains = gains
        updated.savedProfileID = nil
        settings = updated
    }
    func setIntensity(_ value: Double) {
        var updated = settings
        updated.intensity = value
        updated.savedProfileID = nil
        settings = updated
    }
    func profileNameIsAvailable(_ input: String) -> Bool {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && !savedProfiles.contains { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
    }
    func saveProfile(named input: String) {
        guard profileNameIsAvailable(input) else { return }
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let preset = SavedSoundProfile(id: UUID(), name: name, gains: settings.bandGains,
                                      intensity: settings.intensity)
        savedProfiles.append(preset)
        store.savePresets(savedProfiles)
        applyProfile(preset)
    }
    func applyProfile(_ preset: SavedSoundProfile) {
        var updated = settings
        updated.customGains = preset.gains
        updated.intensity = preset.intensity
        updated.savedProfileID = preset.id
        settings = updated.validated()
    }
    func setTempo(_ value: Double) { guard isLocal else { return }; settings.tempo = value }
    func setBypass(_ value: Bool) {
        bypass = value
        if isRunning { audio.apply(settings, local: isLocal, bypass: value) }
    }
    func reset() {
        settings = MixSettings()
        setBypass(false)
    }
    func togglePlayback() {
        if isPowered { stop() } else { start() }
    }
    func start() {
        guard !isPowered else { return }
        if !isLocal { refresh() }
        guard canStart, let source = selectedSource else { return }
        connect(source)
    }

    private func connect(_ source: AudioSource) {
        message = nil
        if !source.isDesktop && !source.isLocal && source.processIDs.isEmpty {
            waitingForSource = true
            return
        }
        waitingForSource = false
        isStarting = true
        let token = UUID(); session = token
        activeProcesses = source.processIDs
        startTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isStarting = false; self.startTask = nil }
            do {
                try Task.checkCancellation()
                if source.isLocal {
                    guard let url = self.localURL else { throw AudioError(message: "Import an audio file first.") }
                    try self.audio.startLocal(url: url, settings: self.settings, bypass: self.bypass) { [weak self] in
                        Task { @MainActor [weak self] in
                            guard let self, self.session == token else { return }
                            self.stop()
                        }
                    }
                } else {
                    try await self.audio.startLive(source: source, settings: self.settings, bypass: self.bypass)
                }
                try Task.checkCancellation()
                self.audio.apply(self.settings, local: source.isLocal, bypass: self.bypass)
                self.hasReceivedSignal = false; self.isRunning = true
                self.sampleRate = self.audio.sampleRate
            } catch is CancellationError {
                self.audio.stop()
            } catch {
                self.audio.stop(); self.message = error.localizedDescription
            }
        }
    }
    func stop() {
        session = UUID()
        startTask?.cancel()
        audio.stop()
        waitingForSource = false; expectedSignalSince = nil
        isRunning = false; peak = 0; received = 0; dropped = 0; underruns = 0
        dspLatency = 0; sampleRate = 0; bypass = false
    }
    func handle(_ url: URL) {
        guard url.scheme == "tonemixer" else { return }
        // Widget actions open the mixer and adjust the current profile.
        // No incoming URL can start or authorize a system capture.
        switch url.host {
        case "standard": setPitch(0)
        case "alternative": setPitch(PitchMath.alternative)
        case "up": setPitch(settings.pitch + 100)
        case "down": setPitch(settings.pitch - 100)
        case "up50": setPitch(settings.pitch + 50)
        case "down50": setPitch(settings.pitch - 50)
        case "profile":
            if let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "name" })?.value,
               let profile = SoundProfile(rawValue: value) { setProfile(profile) }
        case "reset": reset()
        case "stop": stop()
        default: break
        }
    }
}
