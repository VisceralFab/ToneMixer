import AVFAudio
import CoreAudio
import AudioToolbox

/// Connects the HAL capture callback to the engine's render callback.
final class RealtimeFIFO: Sendable {
    private let queue: PCMBuffer

    init(sampleRate: Double) {
        queue = PCMBuffer(capacity: Int(sampleRate * 0.4), target: Int(sampleRate * 0.025))
    }

    var received: UInt64 { queue.received }
    var dropped: UInt64 { queue.dropped }
    var underruns: UInt64 { queue.underruns }
    var invalid: UInt64 { queue.invalid }
    var peak: Float { queue.peak }

    func captureBlock() -> AudioDeviceIOBlock {
        { [self] _, input, _, output, _ in
            queue.write(input)
            PCMBuffer.zero(output) // Only AVAudioEngine plays the wet signal.
        }
    }
    func sourceNode(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [self] silence, _, frames, output in
            let written = queue.read(output, frames: frames)
            silence.pointee = ObjCBool(written == 0)
            return noErr
        }
    }
}
