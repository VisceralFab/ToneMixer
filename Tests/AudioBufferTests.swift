import Foundation
import AVFAudio
import CoreAudio
import Synchronization
import Testing
@testable import ToneMixer

struct AudioBufferTests {
    @Test(arguments: [false, true])
    func stereoLayouts(interleaved: Bool) throws {
        let queue = PCMBuffer(capacity: 32, target: 4)
        let input = try makeBuffer(channels: 2, frames: 8, interleaved: interleaved)
        let output = try makeBuffer(channels: 2, frames: 4, interleaved: !interleaved)
        fill(input, startingAt: 0, scale: 0.1)

        #expect(queue.read(output.mutableAudioBufferList, frames: 4) == 0)
        queue.write(input.audioBufferList)
        #expect(queue.received == 8)
        for start in [0, 4] {
            #expect(queue.read(output.mutableAudioBufferList, frames: 4) == 4)
            let data = try #require(output.floatChannelData)
            for frame in 0..<4 {
                let left = data[0][frame * output.stride]
                let right = data[1][frame * output.stride]
                #expect(abs(left - Float(start + frame) * 0.1) < 0.0001)
                #expect(right == -left)
            }
        }
        #expect(queue.read(output.mutableAudioBufferList, frames: 4) == 0)
        #expect(output.floatChannelData?[0][0] == 0)
        #expect(queue.underruns == 1)
        #expect(abs(queue.peak - 0.7) < 0.002)
        let mono = try makeBuffer(channels: 1, frames: 8)
        queue.write(mono.audioBufferList)
        #expect(queue.invalid == 1)
    }

    @Test func dropsOverflowAndTrimsBacklog() throws {
        let queue = PCMBuffer(capacity: 32, target: 4)
        let input = try makeBuffer(channels: 2, frames: 8)
        let output = try makeBuffer(channels: 2, frames: 4)
        for block in 0..<5 {
            fill(input, startingAt: block * 8)
            queue.write(input.audioBufferList)
        }
        #expect(queue.dropped == 8)
        #expect(queue.read(output.mutableAudioBufferList, frames: 4) == 4)
        #expect(output.floatChannelData?[0][0] == 24)
        #expect(queue.dropped == 32)
    }

    @Test func waveformTracksPeaksAndWraps() throws {
        let envelope = SignalEnvelope(sampleRate: 240)
        #expect(envelope.snapshot().0 == 0)
        let stereo = try makeBuffer(channels: 2, frames: 8, interleaved: true)
        fill(stereo, startingAt: 0, scale: 0.1)
        envelope.append(stereo.audioBufferList, frames: 8)
        let (sequence, peaks) = envelope.snapshot()
        #expect(sequence == 4)
        for (index, peak) in peaks.suffix(4).enumerated() {
            #expect(abs(peak - Float(2 * index + 1) / 10) < 0.001)
        }
        let mono = try makeBuffer(channels: 1, frames: 2)
        let samples = try #require(mono.floatChannelData)
        samples[0][0] = -0.25
        samples[0][1] = -0.5
        for _ in 0..<(SignalEnvelope.binCount + 2) { envelope.append(mono.audioBufferList, frames: 2) }
        let (wrapped, updated) = envelope.snapshot()
        #expect(wrapped == UInt64(SignalEnvelope.binCount + 6))
        #expect(updated.allSatisfy { abs($0 - 0.5) < 0.001 })
    }

    @Test func concurrentProducerAndConsumer() async {
        let queue = PCMBuffer(capacity: 1024, target: 0)
        let finished = Atomic<Bool>(false)
        let blockCount = 4000
        async let producer: Void = {
            defer { finished.store(true, ordering: .releasing) }
            let input = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!, frameCapacity: 32)!
            input.frameLength = 32
            for block in 0..<blockCount {
                fill(input, startingAt: block * 32 + 1)
                queue.write(input.audioBufferList)
                if block.isMultiple(of: 8) { await Task.yield() }
            }
        }()
        let output = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!, frameCapacity: 32)!
        output.frameLength = 32
        let channels = output.floatChannelData!
        var last: Float = 0
        var rendered: UInt64 = 0
        var coherent = true
        while true {
            let producerDone = finished.load(ordering: .acquiring)
            let count = queue.read(output.mutableAudioBufferList, frames: 32)
            if count == 0 {
                if producerDone { break }
                await Task.yield()
            }
            rendered += UInt64(count)
            for index in 0..<Int(count) {
                let value = channels[0][index]
                coherent = coherent && channels[1][index] == -value && value > last
                last = value
            }
        }
        await producer
        #expect(coherent)
        #expect(rendered > 0)
        #expect(rendered + queue.dropped == UInt64(blockCount * 32))
    }
}

private func makeBuffer(channels: AVAudioChannelCount, frames: AVAudioFrameCount, interleaved: Bool = false) throws -> AVAudioPCMBuffer {
    let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, channels: channels, interleaved: interleaved))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
    buffer.frameLength = frames
    return buffer
}

private func fill(_ buffer: AVAudioPCMBuffer, startingAt start: Int, scale: Float = 1) {
    let samples = buffer.floatChannelData!
    for index in 0..<Int(buffer.frameLength) {
        let value = Float(start + index) * scale
        samples[0][index * buffer.stride] = value
        samples[1][index * buffer.stride] = -value
    }
}

extension AudioBufferTests {
    @MainActor @Test func detectsPulsedMajorChord() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1))
        let beat = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 12000))
        beat.frameLength = 12000
        let samples = try #require(beat.floatChannelData)[0]
        for i in 0..<12000 {
            let time = Double(i) / 24000
            let phase = time * 2 * Double.pi
            let chord = sin(261.63 * phase) + sin(329.63 * phase) + sin(392 * phase)
            samples[i] = Float(0.25 * chord * exp(-6 * time))
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            for _ in 0..<16 { try file.write(from: beat) }
        }
        // Optional hardware check for Macs with an audio output device.
        if ProcessInfo.processInfo.environment["TONE_TEST_OUTPUT"] == "1" {
            let service = LiveAudioService()
            defer { service.stop() }
            try service.startLocal(url: url, offset: 1, settings: MixSettings(), bypass: false, volume: 0) {}
            try await Task.sleep(for: .milliseconds(300))
            #expect(service.position > 1)
            service.seek(to: 4, playing: true)
            try await Task.sleep(for: .milliseconds(300))
            #expect((4...5).contains(service.position))
            service.pause()
            service.seek(to: 2, playing: false)
            service.resume()
            try await Task.sleep(for: .milliseconds(300))
            #expect((2...3).contains(service.position))
        }
        let waveform = await TrackOverview.read(url)
        let overview = try #require(waveform)
        #expect(overview.duration == 8)
        #expect(overview.peaks.count <= 2048)
        #expect(overview.peaks.first ?? 0 > 0)
        #expect(overview.peaks.last ?? 0 > 0)
        let analysis = await TrackAnalysis.read(url)
        #expect(analysis?.tempo == 120)
        #expect(analysis?.key == 0)
    }

    @MainActor @Test func independentDeckSettings() {
        let a = LocalDeck()
        let b = LocalDeck()
        let master = MixSettings(pitch: 50)
        a.shift = -2
        a.rate = 1.1
        #expect(a.effects(master).pitch == -150)
        #expect(a.effects(master).tempo == 1.1)
        #expect(b.effects(master) == master)
        a.reset()
        #expect(a.effects(master) == master)
    }
}

extension AudioBufferTests {
    @MainActor @Test func swapAndMatchInBothDirections() throws {
        let mixer = MixerManager()
        let a = mixer.left
        let b = mixer.right
        a.bpm = 74
        b.bpm = 130
        a.rate = try #require(a.matchingRate(to: b))
        #expect(abs(a.effects(MixSettings()).validated().tempo * 74 - 130) < 0.001)
        mixer.fade = 0.25
        mixer.swapDecks()
        #expect(mixer.right === a && mixer.left === b)
        #expect(mixer.fade == 0.75)
        a.reset()
        b.rate = try #require(b.matchingRate(to: a))
        #expect(abs(b.rate * 130 - 74) < 0.001)
        b.bpm = 200
        b.reset()
        #expect(a.matchingRate(to: b) == nil)
    }
}
