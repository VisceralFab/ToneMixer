import CoreAudio
import Darwin
import Synchronization

/// One HAL producer and one render consumer. Only the consumer changes priming state.
final class PCMBuffer: @unchecked Sendable {
    private let samples: UnsafeMutablePointer<Float>
    private let capacity: Int
    private let target: Int
    private let readIndex = Atomic<UInt64>(0)
    private let writeIndex = Atomic<UInt64>(0)
    private let receivedCount = Atomic<UInt64>(0)
    private let droppedCount = Atomic<UInt64>(0)
    private let underrunCount = Atomic<UInt64>(0)
    private let invalidCount = Atomic<UInt64>(0)
    private let peakBits = Atomic<UInt32>(0)
    private var primed = false

    init(capacity: Int, target: Int) {
        precondition(capacity > 0 && target >= 0 && target < capacity)
        self.capacity = capacity
        self.target = target
        samples = .allocate(capacity: capacity * 2)
        samples.initialize(repeating: 0, count: capacity * 2)
    }

    deinit { samples.deallocate() }

    var received: UInt64 { receivedCount.load(ordering: .relaxed) }
    var dropped: UInt64 { droppedCount.load(ordering: .relaxed) }
    var underruns: UInt64 { underrunCount.load(ordering: .relaxed) }
    var invalid: UInt64 { invalidCount.load(ordering: .relaxed) }
    var peak: Float { Float(peakBits.load(ordering: .relaxed)) / 1000 }

    func write(_ input: UnsafePointer<AudioBufferList>) {
        guard let channels = StereoPCM(input) else {
            invalidCount.wrappingAdd(1, ordering: .relaxed)
            return
        }
        let write = writeIndex.load(ordering: .relaxed)
        // Acquire the consumer's release before reusing its slots.
        let read = readIndex.load(ordering: .acquiring)
        let count = min(channels.frames, capacity - Int(write &- read))
        var slot = Int(write % UInt64(capacity)) * 2
        var peak: Float = 0
        for frame in 0..<count {
            let index = frame * channels.stride
            let left = channels.left[index]
            let right = channels.right[index]
            samples[slot] = left
            samples[slot + 1] = right
            slot += 2
            if slot == capacity * 2 { slot = 0 }
            peak = fmaxf(peak, fmaxf(abs(left), abs(right)))
        }
        // Publish PCM only after every sample in the batch has been written.
        writeIndex.store(write &+ UInt64(count), ordering: .releasing)
        receivedCount.wrappingAdd(UInt64(channels.frames), ordering: .relaxed)
        droppedCount.wrappingAdd(UInt64(channels.frames - count), ordering: .relaxed)
        peakBits.store(UInt32(fminf(peak, 1) * 1000), ordering: .relaxed)
    }

    func read(_ output: UnsafeMutablePointer<AudioBufferList>, frames requested: UInt32) -> UInt32 {
        Self.zero(output)
        guard let channels = StereoPCM(UnsafePointer(output)) else { return 0 }
        let frames = min(Int(requested), channels.frames)
        var read = readIndex.load(ordering: .relaxed)
        let write = writeIndex.load(ordering: .acquiring)
        var available = Int(write &- read)
        // Recover from scheduling spikes without letting playback fall further behind.
        if available > target * 4 + frames {
            let skipped = available - target - frames
            read &+= UInt64(skipped)
            available -= skipped
            droppedCount.wrappingAdd(UInt64(skipped), ordering: .relaxed)
        }
        if !primed {
            guard available >= target + frames else { return 0 }
            primed = true
        }
        let count = min(frames, available)
        var slot = Int(read % UInt64(capacity)) * 2
        for frame in 0..<count {
            let index = frame * channels.stride
            channels.left[index] = samples[slot]
            channels.right[index] = samples[slot + 1]
            slot += 2
            if slot == capacity * 2 { slot = 0 }
        }
        // The producer can reuse these slots only after rendering finishes reading them.
        readIndex.store(read &+ UInt64(count), ordering: .releasing)
        if count < frames {
            primed = false
            underrunCount.wrappingAdd(1, ordering: .relaxed)
        }
        return UInt32(count)
    }

    static func zero(_ output: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(output)
        for index in 0..<buffers.count {
            let buffer = buffers[index]
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }
    }

    private struct StereoPCM {
        let left: UnsafeMutablePointer<Float>
        let right: UnsafeMutablePointer<Float>
        let stride: Int
        let frames: Int

        init?(_ list: UnsafePointer<AudioBufferList>) {
            // Core Audio's variable-length list wrapper does not copy or allocate.
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
            guard buffers.count == 1 || buffers.count == 2,
                  let first = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return nil }
            left = first
            let sampleSize = MemoryLayout<Float>.stride
            if buffers.count == 1 {
                guard buffers[0].mNumberChannels == 2 else { return nil }
                right = first + 1
                stride = 2
                frames = Int(buffers[0].mDataByteSize) / (2 * sampleSize)
            } else {
                guard buffers[0].mNumberChannels == 1, buffers[1].mNumberChannels == 1,
                      let second = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return nil }
                right = second
                stride = 1
                frames = Int(min(buffers[0].mDataByteSize, buffers[1].mDataByteSize)) / sampleSize
            }
        }
    }
}
