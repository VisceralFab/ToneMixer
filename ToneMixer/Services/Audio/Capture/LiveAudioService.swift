import Foundation
import Accelerate
import AVFAudio
import CoreAudio

/// AVAudioPlayerNode.stop() may wait for AVFAudio's decoder. Serialize transport
/// commands per deck without inheriting the caller's interactive priority.
private final class FileTransport: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.visceral.tm.transport", qos: .default)
    private let player: AVAudioPlayerNode
    private let file: AVAudioFile
    let length: AVAudioFramePosition

    // Only the queue uses the node and file after setup. The main actor reads
    // player time only when all submitted commands have finished.
    @MainActor private var pending = 0

    init(player: AVAudioPlayerNode, file: AVAudioFile) {
        self.player = player
        self.file = file
        length = file.length
    }

    @MainActor var elapsed: Double? {
        guard pending == 0, let time = player.lastRenderTime,
              let position = player.playerTime(forNodeTime: time) else { return nil }
        return Double(position.sampleTime) / position.sampleRate
    }

    @MainActor func submit(_ command: @escaping @Sendable (AVAudioPlayerNode, AVAudioFile) -> Void) {
        pending += 1
        queue.async(qos: .default, flags: .enforceQoS) { [self] in
            command(player, file)
            Task { @MainActor in self.pending -= 1 }
        }
    }
}

/// Main actor owns lifecycle and parameter updates. Audio callbacks never touch UI state.
@MainActor
final class LiveAudioService {
    private var graph: AudioGraph?
    private var tap: ProcessTap?
    private var fifo: RealtimeFIFO?
    private(set) var outputID: AudioObjectID?
    private(set) var sampleRate: Double = 0
    private var transport: FileTransport?
    private var scopedURL: URL?
    var received: UInt64 { fifo?.received ?? 0 }
    var dropped: UInt64 { fifo?.dropped ?? 0 }
    var underruns: UInt64 { fifo?.underruns ?? 0 }
    var invalid: UInt64 { fifo?.invalid ?? 0 }
    var peak: Float { fifo?.peak ?? 0 }
    var waveform: [Float] { graph?.waveform ?? [] }
    var reportedLatency: Double { graph?.reportedLatency ?? 0 }
    var running: Bool { graph?.engine.isRunning ?? false }

    func startLive(source: AudioSource, settings: MixSettings, bypass: Bool) async throws {
        stop()
        do {
            let output = try HALProperties.defaultOutput()
            let rate = try HALProperties.read(output, kAudioDevicePropertyNominalSampleRate, initial: Float64(0))
            guard rate >= 32_000, rate <= 192_000, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else {
                throw AudioError(message: "Unsupported stereo sample rate.")
            }
            let buffer = RealtimeFIFO(sampleRate: rate)
            let graph = AudioGraph()
            self.graph = graph; fifo = buffer
            try graph.configure(input: buffer.sourceNode(format: format), format: format, outputDevice: output)
            graph.apply(settings, local: false, bypass: bypass)
            // Start silent output first so our own process has a HAL object ID.
            // Fail closed rather than risk recapturing our output in Desktop mode.
            try graph.start()
            var own: AudioObjectID?
            for _ in 0..<12 {
                try Task.checkCancellation()
                own = try? HALProperties.processObject(pid: ProcessInfo.processInfo.processIdentifier)
                if own != nil { break }
                try await Task.sleep(for: .milliseconds(30))
            }
            guard let own else { throw AudioError(message: "Could not exclude ToneMixer from the audio tap. Try Start again.") }
            try Task.checkCancellation()
            let processTap = ProcessTap(); tap = processTap
            try processTap.start(source: source, ownProcessID: own, output: output, sampleRate: rate, fifo: buffer)
            outputID = output; sampleRate = rate
        } catch { stop(); throw error }
    }
    private var startFrame: AVAudioFramePosition = 0
    private var generation = UUID()
    private var completion: (@MainActor @Sendable () -> Void)?
    private var ramp: Task<Void, Never>?
    private var currentRate = 1.0

    private var lastPosition = 0.0
    var position: Double {
        guard let transport, sampleRate > 0 else { return 0 }
        if let elapsed = transport.elapsed {
            lastPosition = Double(startFrame) / sampleRate + elapsed
        }
        return lastPosition
    }

    func seek(to seconds: Double, playing: Bool) {
        schedule(seconds, playing: playing, replacing: true)
    }

    private func schedule(_ seconds: Double, playing: Bool, replacing: Bool) {
        guard let transport else { return }
        let id = UUID()
        generation = id
        let frame = min(transport.length - 1, max(0, Int64(seconds * sampleRate)))
        startFrame = frame
        lastPosition = Double(frame) / sampleRate
        let count = AVAudioFrameCount(transport.length - frame)
        transport.submit { [weak self] player, file in
            if replacing { player.stop() }
            player.scheduleSegment(file, startingFrame: frame, frameCount: count,
                                   at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.generation == id else { return }
                    self.completion?()
                }
            }
            if playing { player.play() }
        }
    }

    func changeRate(_ target: Double) {
        guard let graph else { return }
        ramp?.cancel()
        let initial = currentRate
        let steps = abs(target - initial) > 0.025 ? 15 : 3
        ramp = Task { [weak self] in
            for index in 1...steps {
                guard let self, !Task.isCancelled else { return }
                currentRate = initial + (target - initial) * Double(index) / Double(steps)
                graph.setRate(currentRate)
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }

    func startLocal(url: URL, offset: Double, settings: MixSettings, bypass: Bool, volume: Float, onCompletion: @escaping @MainActor @Sendable () -> Void) throws {
        stop()
        if url.startAccessingSecurityScopedResource() { scopedURL = url }
        do {
            let file = try AVAudioFile(forReading: url)
            guard file.processingFormat.channelCount <= 2, file.length > 0, file.length <= Int64(UInt32.max) else { throw AudioError(message: "Choose a nonempty mono or stereo audio file.") }
            let player = AVAudioPlayerNode()
            let graph = AudioGraph()
            self.graph = graph
            try graph.configure(input: player, format: file.processingFormat)
            graph.apply(settings, local: true, bypass: bypass)
            try graph.start()
            completion = onCompletion
            currentRate = bypass ? 1 : settings.tempo
            sampleRate = file.processingFormat.sampleRate
            setVolume(volume)
            transport = FileTransport(player: player, file: file)
            schedule(offset, playing: true, replacing: false)
        } catch { stop(); throw error }
    }
    func setVolume(_ value: Float) { graph?.engine.mainMixerNode.outputVolume = value }
    func pause() { transport?.submit { player, _ in player.pause() } }
    func resume() { transport?.submit { player, _ in player.play() } }
    func apply(_ settings: MixSettings, local: Bool, bypass: Bool) {
        ramp?.cancel()
        currentRate = bypass ? 1 : settings.tempo
        graph?.apply(settings, local: local, bypass: bypass)
    }
    func stop() {
        // Stop the processed output before unmuting captured sources to avoid a shutdown overlap.
        ramp?.cancel()
        generation = UUID()
        completion = nil
        if let transport {
            setVolume(0)
            // Keep the old graph and security scope alive until the last command drains.
            transport.submit { [graph, scopedURL] player, _ in
                player.stop()
                Task { @MainActor in
                    graph?.stop()
                    scopedURL?.stopAccessingSecurityScopedResource()
                }
            }
        } else {
            graph?.stop()
            scopedURL?.stopAccessingSecurityScopedResource()
        }
        tap?.stop(); tap = nil
        transport = nil; graph = nil; fifo = nil
        scopedURL = nil; outputID = nil; sampleRate = 0
    }
}

/// Estimate tempo from onset autocorrelation and key from pitch-class energy.
struct TrackAnalysis: Sendable {
    let tempo: Double?
    let key: Int?

    @concurrent static func read(_ url: URL) async -> Self? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let size = Int((format.sampleRate / 100).rounded())
        guard size > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(size)) else { return nil }
        let stride = max(1, Int(format.sampleRate / 5000))
        let coefficients = (36...83).map { note in
            2 * cos(2 * Double.pi * 440 * pow(2, Double(note - 69) / 12) * Double(stride) / format.sampleRate)
        }
        var chroma = Array(repeating: 0.0, count: 12)
        var onsets = [Double]()
        var window = [Double]()
        var previous = 0.0
        file.framePosition = min(file.length / 5, Int64(format.sampleRate * 30))
        for frame in 0..<4500 {
            guard !Task.isCancelled else { return nil }
            guard (try? file.read(into: buffer)) != nil, buffer.frameLength == size,
                  let channels = buffer.floatChannelData else { break }
            var energy = 0.0
            for i in Swift.stride(from: 0, to: size, by: stride) {
                let x = Double(channels[0][i])
                energy += x * x
                window.append(x)
            }
            onsets.append(max(0, sqrt(energy) - previous))
            previous = sqrt(energy)
            if frame % 20 == 19 {
                for (note, c) in coefficients.enumerated() {
                    var a = 0.0, b = 0.0
                    for x in window {
                        let next = x + c * a - b
                        b = a
                        a = next
                    }
                    chroma[note % 12] += sqrt(max(0, a*a + b*b - c*a*b))
                }
                window.removeAll(keepingCapacity: true)
            }
        }
        guard onsets.count > 200, chroma.max() ?? 0 > 0 else { return nil }
        var best = 0.0, lag = 0
        for offset in 33...85 {
            var score = 0.0
            for i in offset..<onsets.count {
                score += onsets[i] * onsets[i-offset]
            }
            if score > best { best = score; lag = offset }
        }
        let profiles = [[6.35,2.23,3.48,2.33,4.38,4.09,2.52,5.19,2.39,3.66,2.29,2.88],
                        [6.33,2.68,3.52,5.38,2.6,3.53,2.54,4.75,3.98,2.69,3.34,3.17]]
        var highest = -Double.infinity, key = 0
        for candidate in 0..<24 {
            let profile = profiles[candidate / 12]
            let mean = profile.reduce(0,+) / 12
            var score = 0.0
            for i in 0..<12 { score += chroma[(i + candidate) % 12] * (profile[i] - mean) }
            if score > highest { highest = score; key = candidate }
        }
        return Self(tempo: lag == 0 ? nil : (60 * format.sampleRate / Double(size * lag)).rounded(), key: key)
    }
}

/// Keep a bounded overview, independent of track duration and playback position.
struct TrackOverview: Sendable {
    let duration: Double
    let peaks: [Float]

    @concurrent static func read(_ url: URL) async -> Self? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let file = try? AVAudioFile(forReading: url), file.length > 0,
              file.length <= Int64(UInt32.max), file.processingFormat.channelCount <= 2,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 32768)
        else { return nil }
        let bucket = max(1, Int((file.length + 2047) / 2048))
        var peaks = [Float](repeating: 0, count: (Int(file.length) + bucket - 1) / bucket)
        while file.framePosition < file.length {
            let start = Int(file.framePosition)
            guard !Task.isCancelled, (try? file.read(into: buffer)) != nil,
                  buffer.frameLength > 0, let channels = buffer.floatChannelData else { return nil }
            var offset = 0
            while offset < Int(buffer.frameLength) {
                let index = (start + offset) / bucket
                let count = min(Int(buffer.frameLength) - offset, bucket - (start + offset) % bucket)
                for channel in 0..<Int(file.processingFormat.channelCount) {
                    var peak: Float = 0
                    vDSP_maxmgv(channels[channel] + offset, 1, &peak, vDSP_Length(count))
                    peaks[index] = max(peaks[index], peak)
                }
                offset += count
            }
        }
        return Self(duration: Double(file.length) / file.processingFormat.sampleRate, peaks: peaks)
    }
}
