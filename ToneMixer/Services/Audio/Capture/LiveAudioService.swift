import Foundation
import AVFAudio
import CoreAudio

/// Main actor owns lifecycle and parameter updates. Audio callbacks never touch UI state.
@MainActor
final class LiveAudioService {
    private var graph: AudioGraph?
    private var tap: ProcessTap?
    private var fifo: RealtimeFIFO?
    private(set) var outputID: AudioObjectID?
    private(set) var sampleRate: Double = 0
    private var filePlayer: AVAudioPlayerNode?
    private var localFile: AVAudioFile?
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
    func startLocal(url: URL, settings: MixSettings, bypass: Bool, onCompletion: @escaping @Sendable () -> Void) throws {
        stop()
        if url.startAccessingSecurityScopedResource() { scopedURL = url }
        do {
            let file = try AVAudioFile(forReading: url)
            guard file.processingFormat.channelCount <= 2, file.length > 0 else { throw AudioError(message: "Choose a nonempty mono or stereo audio file.") }
            let player = AVAudioPlayerNode()
            let graph = AudioGraph()
            self.graph = graph; filePlayer = player; localFile = file
            try graph.configure(input: player, format: file.processingFormat)
            graph.apply(settings, local: true, bypass: bypass)
            try graph.start()
            player.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { _ in onCompletion() }
            player.play()
            outputID = try? HALProperties.defaultOutput()
            sampleRate = file.processingFormat.sampleRate
        } catch { stop(); throw error }
    }
    func apply(_ settings: MixSettings, local: Bool, bypass: Bool) { graph?.apply(settings, local: local, bypass: bypass) }
    func stop() {
        // Stop the processed output before unmuting captured sources to avoid a shutdown overlap.
        filePlayer?.stop(); graph?.stop()
        tap?.stop(); tap = nil
        filePlayer = nil; localFile = nil; graph = nil; fifo = nil
        if let scopedURL { scopedURL.stopAccessingSecurityScopedResource() }
        scopedURL = nil; outputID = nil; sampleRate = 0
    }
}
