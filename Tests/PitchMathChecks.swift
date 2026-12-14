import Foundation

@main
struct PitchMathChecks {
    static func main() {
        precondition(abs(PitchMath.alternative - (-31.766653633429282)) < 0.000001)
        precondition(abs(PitchMath.reference(PitchMath.alternative) - 432) < 0.000001)
        precondition(PitchMath.reference(0) == 440)
        precondition(PitchMath.clamp(5000) == 1000)
        precondition(PitchMath.clamp(-5000) == -1000)
        precondition(PitchMath.clamp(.nan) == 0)
        precondition(PitchMath.sliderValue(26, snap: true) == 50)
        precondition(PitchMath.sliderValue(-24, snap: true) == 0)
        precondition(PitchMath.sliderValue(PitchMath.alternative, snap: false) == PitchMath.alternative)
        precondition(PitchMath.isSelected(PitchMath.alternative, PitchMath.alternative))
        precondition(!PitchMath.isSelected(-100, PitchMath.alternative))
        for profile in SoundProfile.allCases {
            precondition(profile.gains.count == SoundProfile.frequencies.count)
            precondition(profile.gains.allSatisfy { abs($0) <= 3 })
        }
        precondition(SoundProfile.frequencies.count == SoundProfile.bandTitles.count)
        let invalid = MixSettings(pitch: 3000, profile: .crisp, intensity: 3, tempo: 4, customGains: [1]).validated()
        precondition(invalid.pitch == 1000 && invalid.intensity == 1 && invalid.tempo == 1.5)
        precondition(invalid.customGains == nil && invalid.effectiveGains == SoundProfile.crisp.gains)
        let previousData = Data(#"{"pitch":1200,"profile":"warm","intensity":0.5,"volume":0.75,"tempo":1}"#.utf8)
        let loaded = try! JSONDecoder().decode(MixSettings.self, from: previousData).validated()
        precondition(loaded.pitch == 1000 && loaded.effectiveGains == SoundProfile.warm.gains.map { $0 * 0.5 })
        let custom = MixSettings(intensity: 0.5, customGains: Array(repeating: -20, count: 10)).validated()
        precondition(custom.effectiveGains == Array(repeating: -6, count: 10))
        let saved = try! JSONEncoder().encode(custom)
        precondition((try! JSONDecoder().decode(MixSettings.self, from: saved)) == custom)
        print("PASS: pitch bounds and snap, all ten EQ bands, and settings migration")
    }
}
