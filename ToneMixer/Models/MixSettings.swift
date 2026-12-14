import Foundation

struct MixSettings: Codable, Equatable, Sendable {
    var pitch: Double = 0
    var profile: SoundProfile = .original
    var intensity: Double = 1
    var tempo: Double = 1
    var customGains: [Float]?
    var savedProfileID: UUID?

    var bandGains: [Float] { customGains ?? profile.gains }
    var effectiveGains: [Float] { bandGains.map { $0 * Float(intensity) } }

    func validated() -> Self {
        var result = self
        result.pitch = PitchMath.clamp(pitch)
        result.intensity = intensity.isFinite ? min(1, max(0, intensity)) : 1
        result.tempo = tempo.isFinite ? min(1.5, max(0.5, tempo)) : 1
        if let customGains {
            let limits = SoundProfile.gainLimits
            result.customGains = customGains.count == SoundProfile.frequencies.count
                ? customGains.map { $0.isFinite ? min(limits.upperBound, max(limits.lowerBound, $0)) : 0 }
                : nil
        }
        if result.customGains == nil { result.savedProfileID = nil }
        return result
    }
}
