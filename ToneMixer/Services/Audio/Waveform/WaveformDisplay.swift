import Foundation

/// Follow the sample clock between tap deliveries and interpolate a delayed read head.
struct WaveformDisplay {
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
            let speed = SignalEnvelope.binsPerSecond + min(30, max(-30, correction))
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
