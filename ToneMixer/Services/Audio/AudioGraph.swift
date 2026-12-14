import AVFAudio
import AudioToolbox
import CoreAudio
import Foundation

/// Same Apple DSP graph for local files and captured PCM. No third-party DSP.
@MainActor
final class AudioGraph {
    let engine = AVAudioEngine()
    private let pitch = AVAudioUnitTimePitch()
    private let eq = AVAudioUnitEQ(numberOfBands: SoundProfile.frequencies.count)
    private let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0,
        componentFlagsMask: 0
    ))
    private var envelope: SignalEnvelope?
    private var display = WaveformDisplay()

    func configure(input: AVAudioNode, format: AVAudioFormat) throws {
        engine.attach(input); engine.attach(pitch); engine.attach(eq); engine.attach(limiter)
        engine.connect(input, to: pitch, format: format)
        engine.connect(pitch, to: eq, format: format)
        engine.connect(eq, to: limiter, format: format)
        engine.connect(limiter, to: engine.mainMixerNode, format: format)
        for (index, band) in eq.bands.enumerated() {
            band.filterType = .parametric
            band.frequency = min(SoundProfile.frequencies[index], Float(format.sampleRate * 0.45))
            band.bandwidth = 1 // octave
            band.bypass = false
        }
        let envelope = try SignalEnvelope(sampleRate: format.sampleRate)
        if #available(macOS 27, *) {
            try limiter.installAudioTap(onBus: 0, bufferSize: AVAudioFrameCount((format.sampleRate * 0.105).rounded(.up)), format: nil) { buffer, _ in
                buffer.withUnsafeAudioBufferList {
                    envelope.append($0, frames: UInt32(buffer.frameLength))
                }
            }
        } else {
            let observe: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void = { buffer, _ in
                envelope.append(buffer.audioBufferList, frames: buffer.frameLength)
            }
            limiter.installTap(onBus: 0, bufferSize: 1024, format: nil, block: observe)
        }
        self.envelope = envelope
    }
    func apply(_ value: MixSettings, local: Bool, bypass: Bool) {
        let settings = value.validated()
        pitch.pitch = bypass ? 0 : Float(settings.pitch)
        pitch.rate = local && !bypass ? Float(settings.tempo) : 1
        pitch.bypass = bypass || (abs(pitch.pitch) < 0.001 && abs(pitch.rate - 1) < 0.001)
        let gains = settings.effectiveGains
        for (index, band) in eq.bands.enumerated() { band.gain = gains[index] }
        let boost = max(0, gains.max() ?? 0)
        // Reserve headroom for the largest boost and limit overlapping peaks after EQ.
        eq.globalGain = -boost
        limiter.bypass = bypass || boost == 0
        eq.bypass = bypass || gains.allSatisfy { $0 == 0 }
    }
    func start() throws { engine.prepare(); try engine.start() }
    func stop() {
        engine.stop()
        if envelope != nil { limiter.removeTap(onBus: 0) }
        envelope = nil
        display = WaveformDisplay()
    }
    var reportedLatency: Double { pitch.bypass ? 0 : pitch.latency }
    var waveform: [Float] {
        guard let (sequence, peaks) = envelope?.snapshot() else { return [] }
        return display.samples(sequence: sequence, peaks: peaks, now: ProcessInfo.processInfo.systemUptime)
    }
}

/// Follow the sample clock between tap deliveries and interpolate a delayed read head.
struct WaveformDisplay {
    static let binsPerSecond = 120.0
    private var position: Double?
    private var lastTime: TimeInterval?
    private var lastArrival: TimeInterval = 0
    private var lastSequence: UInt64 = 0

    mutating func samples(sequence: UInt64, peaks: [Float], now: TimeInterval) -> [Float] {
        guard sequence > 0 else { return [] }
        if sequence != lastSequence {
            lastArrival = now
            lastSequence = sequence
        }
        let delay = 18.0
        let newest = Double(sequence)
        let elapsed = now - (lastTime ?? now)
        let playhead: Double
        if let position, elapsed < 0.35 {
            let correction = (newest - delay - position) * 2
            let speed = Self.binsPerSecond + min(30, max(-30, correction))
            playhead = min(newest, position + max(0, elapsed) * speed)
        } else {
            playhead = newest - delay
        }
        position = playhead
        lastTime = now
        let fade = Float(max(0, 1 - max(0, now - lastArrival - 0.25) / 0.30))
        let readOffset = Double(peaks.count - 1) - (newest - playhead)
        return (0..<72).map { index in
            let bin = readOffset - Double(71 - index)
            let lower = Int(bin.rounded(.down))
            guard peaks.indices.contains(lower) else { return 0 }
            let fraction = Float(bin - Double(lower))
            let next = peaks[min(lower + 1, peaks.count - 1)]
            return (peaks[lower] + (next - peaks[lower]) * fraction) * fade
        }
    }
}

/// One audio callback writes bounded peak bins, and the UI reads atomic snapshots.
private final class SignalEnvelope: @unchecked Sendable {
    private let pointer: OpaquePointer

    init(sampleRate: Double) throws {
        guard let pointer = ToneWaveformCreate(UInt32(max(1, (sampleRate / WaveformDisplay.binsPerSecond).rounded()))) else {
            throw AudioError(message: "Could not allocate the signal display.")
        }
        self.pointer = pointer
    }

    deinit { ToneWaveformDestroy(pointer) }

    func append(_ buffers: UnsafePointer<AudioBufferList>, frames: UInt32) {
        ToneWaveformWrite(pointer, buffers, frames)
    }

    func snapshot() -> (UInt64, [Float]) {
        var sequence: UInt64 = 0
        let peaks = Array<Float>(unsafeUninitializedCapacity: Int(ToneWaveformBinCount)) { bins, count in
            sequence = ToneWaveformRead(pointer, bins.baseAddress)
            count = bins.count
        }
        return (sequence, peaks)
    }
}
