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
