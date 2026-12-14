import AVFAudio
import CoreAudio
import AudioToolbox

/// The pointer is immutable; its C implementation has one producer, one consumer,
/// and atomic cross-thread state. Both callbacks retain this object until stopped.
final class RealtimeFIFO: @unchecked Sendable {
    private let pointer: OpaquePointer
    init(sampleRate: Double) throws {
        guard let queue = ToneQueueCreate(UInt32(sampleRate * 0.4), UInt32(sampleRate * 0.025)) else {
            throw AudioError(message: "Could not allocate audio buffer.")
        }
        pointer = queue
    }
    deinit { ToneQueueDestroy(pointer) }
    var received: UInt64 { ToneQueueReceived(pointer) }
    var dropped: UInt64 { ToneQueueDropped(pointer) }
    var underruns: UInt64 { ToneQueueUnderruns(pointer) }
    var invalid: UInt64 { ToneQueueInvalid(pointer) }
    var peak: Float { ToneQueuePeak(pointer) }

    func captureBlock() -> AudioDeviceIOBlock {
        { [self] _, input, _, output, _ in
            ToneQueueWrite(pointer, input)
            ToneZeroBuffers(output) // Only AVAudioEngine plays the wet signal.
        }
    }
    func sourceNode(format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { [self] silence, _, frames, output in
            let written = ToneQueueRead(pointer, output, frames)
            silence.pointee = ObjCBool(written == 0)
            return noErr
        }
    }
}
