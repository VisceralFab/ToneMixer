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

    func configure(input: AVAudioNode, format: AVAudioFormat, outputDevice: AudioDeviceID? = nil) throws {
        if let outputDevice {
            guard let outputUnit = engine.outputNode.audioUnit else {
                throw AudioError(message: "Could not access the audio output unit.")
            }
            var device = outputDevice
            try AudioError.check(
                AudioUnitSetProperty(
                    outputUnit,
                    kAudioOutputUnitProperty_CurrentDevice,
                    kAudioUnitScope_Global,
                    0,
                    &device,
                    UInt32(MemoryLayout<AudioDeviceID>.size)
                ),
                "Route processed audio to the selected output"
            )
        }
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
        guard outputDevice != nil else { return }
        let envelope = SignalEnvelope(sampleRate: format.sampleRate)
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
        pitch.bypass = bypass || (!local && abs(pitch.pitch) < 0.001 && abs(pitch.rate - 1) < 0.001)
        let gains = settings.effectiveGains
        for (index, band) in eq.bands.enumerated() { band.gain = gains[index] }
        let boost = max(0, gains.max() ?? 0)
        // Reserve headroom for the largest boost and limit overlapping peaks after EQ.
        eq.globalGain = -boost
        limiter.bypass = bypass || boost == 0
        eq.bypass = bypass || gains.allSatisfy { $0 == 0 }
    }
    func setRate(_ rate: Double) { pitch.rate = Float(rate) }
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
