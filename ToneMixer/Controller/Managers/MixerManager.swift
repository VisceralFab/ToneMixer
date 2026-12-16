import SwiftUI
import WidgetKit
import Observation
import AppKit
import CoreAudio

/// Single state shared by the main window and menu-bar panel.
@MainActor @Observable
final class MixerManager {
    private(set) var sources: [AudioSource] = []
    private(set) var selectedID = AudioSource.desktop.id
    private(set) var selectedName = AudioSource.desktop.name
    private(set) var left = LocalDeck()
    private(set) var right = LocalDeck()
    var fade = 0.5 {
        didSet {
            guard isLocal, isRunning, fade != oldValue, fadeTask == nil else { return }
            fadeTask = Task { [weak self] in
                while let self, !Task.isCancelled {
                    let delta = fade - appliedFade
                    appliedFade += delta * 0.45
                    if abs(delta) < 0.001 {
                        updateVolumes()
                        return
                    }
                    setBalance(appliedFade)
                    try? await Task.sleep(for: .milliseconds(8))
                }
            }
        }
    }
    @ObservationIgnored private var fadeTask: Task<Void, Never>?
    @ObservationIgnored private var appliedFade = 0.5
    @ObservationIgnored private var widgetUpdate: Task<Void, Never>?
    private func publishPitch() {
        widgetUpdate?.cancel()
        let pitch = settings.pitch
        widgetUpdate = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            UserDefaults(suiteName: "8U8G9Z52A7.com.visceral.tm.shared")?.set(pitch, forKey: "pitch")
            WidgetCenter.shared.reloadTimelines(ofKind: "ToneMixerPitchWidget")
        }
    }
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
            if oldValue.pitch != settings.pitch { publishPitch() }
            applyEffects()
        }
    }
    @ObservationIgnored private let store: ProfileStore
    @ObservationIgnored private let audio = LiveAudioService()
    @ObservationIgnored private var profiles: [String: MixSettings] = [:]
    @ObservationIgnored private var monitor: Timer?
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private var activeProcesses: [AudioObjectID] = []
    @ObservationIgnored private var hasReceivedSignal = false
    @ObservationIgnored private var expectedSignalSince: Date?

    init(store: ProfileStore = ProfileStore()) {
        self.store = store
        self.profiles = store.load()
        self.settings = profiles[AudioSource.desktop.id] ?? MixSettings()
        self.savedProfiles = store.loadPresets()
        publishPitch()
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
        if isLocal { return left.url != nil || right.url != nil }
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
            Task { @MainActor [weak self] in self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        monitor = timer
    }
    private func poll() {
        guard isLocal else { refresh(); return }
        for deck in [left, right] where deck.active && !deck.audio.running {
            deck.stop()
            message = "Audio output changed. Restart playback."
            updateVolumes()
        }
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
        guard !isLocal else { return }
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
    func load(_ url: URL, into deck: LocalDeck) {
        guard isLocal else { return }
        deck.load(url)
        message = nil
        updateVolumes()
    }

    func swapDecks() {
        let previous = left
        left = right
        right = previous
        fade = 1 - fade
        updateVolumes()
    }

    private func updateVolumes() {
        guard isLocal else { return }
        let playing = left.playing || right.playing
        if playing != isRunning { isRunning = playing }
        fadeTask?.cancel()
        fadeTask = nil
        appliedFade = fade
        setBalance(fade)
    }

    private func setBalance(_ fade: Double) {
        left.audio.setVolume(right.url == nil ? 1 : Float(1 - fade))
        right.audio.setVolume(left.url == nil ? 1 : Float(fade))
    }

    func applyEffects() {
        if isLocal {
            for deck in [left, right] {
                deck.audio.apply(deck.effects(settings), local: true, bypass: bypass)
            }
        } else if isRunning {
            audio.apply(settings, local: false, bypass: bypass)
        }
    }

    func toggle(_ deck: LocalDeck) {
        guard isLocal, let url = deck.url else { return }
        message = nil
        defer { updateVolumes() }
        if deck.playing {
            deck.pause()
        } else if deck.active {
            deck.audio.resume()
            deck.playing = true
        } else {
            let token = deck.token
            do {
                try deck.audio.startLocal(url: url, offset: deck.cue, settings: deck.effects(settings), bypass: bypass,
                                          volume: left.url == nil || right.url == nil ? 1 : Float(deck === left ? 1 - fade : fade)) { [weak self, weak deck] in
                    guard let self, let deck, token == deck.token else { return }
                    deck.stop()
                    self.updateVolumes()
                }
                deck.active = true
                deck.playing = true
            } catch { message = error.localizedDescription }
        }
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
    func setBypass(_ value: Bool) {
        bypass = value
        applyEffects()
    }
    func reset() {
        if isLocal { left.reset(); right.reset(); fade = 0.5 }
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
        if isLocal { toggle(left); toggle(right) } else { connect(source) }
    }

    private func connect(_ source: AudioSource) {
        message = nil
        if !source.isDesktop && !source.isLocal && source.processIDs.isEmpty {
            waitingForSource = true
            return
        }
        waitingForSource = false
        isStarting = true
        activeProcesses = source.processIDs
        startTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isStarting = false; self.startTask = nil }
            do {
                try Task.checkCancellation()
                try await self.audio.startLive(source: source, settings: self.settings, bypass: self.bypass)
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
        fadeTask?.cancel()
        fadeTask = nil
        left.stop(); right.stop()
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

@MainActor @Observable
final class LocalDeck {
    let audio = LiveAudioService()
    private(set) var token = UUID()
    private(set) var url: URL?
    var playing = false
    var active = false
    private(set) var loadingWave = false
    private(set) var overview: TrackOverview?
    private(set) var cue = 0.0
    var position: Double { playing ? audio.position : cue }
    @ObservationIgnored private var overviewTask: Task<Void, Never>?

    func seek(_ seconds: Double) {
        guard let overview else { return }
        cue = min(max(seconds, 0), max(0, overview.duration - 0.001))
        if active { audio.seek(to: cue, playing: playing) }
    }

    func pause() {
        cue = position
        audio.pause()
        playing = false
    }

    var rate = 1.0 {
        didSet { if active && rate != oldValue { audio.changeRate(rate) } }
    }
    var shift = 0.0
    var bpm: Double?
    var key: Int?
    var analyzing = false
    @ObservationIgnored private var analysis: Task<Void, Never>?

    func load(_ file: URL) {
        stop()
        reset()
        url = file
        bpm = nil
        key = nil
        loadingWave = true
        overview = nil
        overviewTask?.cancel()
        overviewTask = Task(priority: .utility) {
            let result = await TrackOverview.read(file)
            guard !Task.isCancelled else { return }
            loadingWave = false
            overview = result
        }
        analyzing = true
        analysis?.cancel()
        analysis = Task(priority: .utility) {
            let result = await TrackAnalysis.read(file)
            guard !Task.isCancelled else { return }
            bpm = result?.tempo
            key = result?.key
            analyzing = false
        }
    }

    func effects(_ master: MixSettings) -> MixSettings {
        var mix = master
        mix.pitch = PitchMath.clamp(master.pitch + shift * 100)
        mix.tempo = rate
        return mix
    }

    func matchingRate(to other: LocalDeck) -> Double? {
        guard let source = bpm, let target = other.bpm, source > 0 else { return nil }
        let ratio = target * other.rate / source
        return MixSettings.tempoLimits.contains(ratio) ? ratio : nil
    }

    func reset() { rate = 1; shift = 0 }
    func stop() {
        token = UUID()
        cue = 0
        audio.stop()
        playing = false
        active = false
    }
}
