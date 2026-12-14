import CoreAudio
import Darwin
import Synchronization

/// The audio tap owns the pending bin. Atomic tags let the UI detect overwritten slots.
final class SignalEnvelope: @unchecked Sendable {
    static let binCount = 144
    static let binsPerSecond = 120.0
    private let slots: UnsafeMutablePointer<Atomic<UInt64>>
    private let framesPerBin: Int
    private let latest = Atomic<UInt64>(0)
    private var pendingFrames = 0
    private var pendingPeak: Float = 0

    init(sampleRate: Double) {
        framesPerBin = max(1, Int((sampleRate / Self.binsPerSecond).rounded()))
        slots = .allocate(capacity: Self.binCount)
        for index in 0..<Self.binCount { (slots + index).initialize(to: Atomic(0)) }
    }

    deinit {
        slots.deinitialize(count: Self.binCount)
        slots.deallocate()
    }

    func append(_ input: UnsafePointer<AudioBufferList>, frames: UInt32) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard buffers.count > 0 else { return }
        var count = Int(frames)
        for index in 0..<buffers.count {
            let buffer = buffers[index]
            guard buffer.mData != nil, buffer.mNumberChannels > 0 else { return }
            count = min(count, Int(buffer.mDataByteSize) / MemoryLayout<Float>.stride / Int(buffer.mNumberChannels))
        }
        var sequence = latest.load(ordering: .relaxed)
        for frame in 0..<count {
            for index in 0..<buffers.count {
                let buffer = buffers[index]
                let channels = Int(buffer.mNumberChannels)
                let samples = buffer.mData!.assumingMemoryBound(to: Float.self) + frame * channels
                for channel in 0..<channels { pendingPeak = fmaxf(pendingPeak, abs(samples[channel])) }
            }
            pendingFrames += 1
            if pendingFrames == framesPerBin {
                sequence += 1
                let peak = UInt64(fminf(pendingPeak, 1) * Float(UInt16.max))
                slots[Int(sequence % UInt64(Self.binCount))].store(sequence << 16 | peak, ordering: .relaxed)
                pendingFrames = 0
                pendingPeak = 0
            }
        }
        latest.store(sequence, ordering: .releasing)
    }

    /// The UI allocates its snapshot. The tap only writes to slots allocated at setup.
    func snapshot() -> (UInt64, [Float]) {
        let sequence = latest.load(ordering: .acquiring)
        let peaks = (0..<Self.binCount).map { index -> Float in
            let age = UInt64(Self.binCount - 1 - index)
            guard sequence > age else { return 0 }
            let expected = sequence - age
            let packed = slots[Int(expected % UInt64(Self.binCount))].load(ordering: .relaxed)
            return packed >> 16 == expected ? Float(packed & 0xFFFF) / Float(UInt16.max) : 0
        }
        return (sequence, peaks)
    }
}
