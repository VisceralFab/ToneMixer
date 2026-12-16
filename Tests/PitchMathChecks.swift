import Foundation
import Testing
@testable import ToneMixer

struct PitchMathChecks {
    @Test func crossfaderSnap() {
        for point in [0.25, 0.5, 0.75] {
            #expect(Crossfader.snap(point - 0.01) == point)
            #expect(Crossfader.snap(point + 0.01) == point)
            #expect(Crossfader.snap(point) == point)
        }
        for value in [0, 0.01, 0.23, 0.27, 0.48, 0.52, 0.73, 0.77, 0.99, 1] {
            #expect(Crossfader.snap(value) == value)
        }
    }

    @Test func pitchAndSettings() throws {
        #expect(abs(PitchMath.alternative - (-31.766653633429282)) < 0.000001)
        #expect(abs(PitchMath.reference(PitchMath.alternative) - 432) < 0.000001)
        #expect(PitchMath.reference(0) == 440)
        #expect(PitchMath.clamp(5000) == 1000)
        #expect(PitchMath.clamp(-5000) == -1000)
        #expect(PitchMath.clamp(.nan) == 0)
        #expect(PitchMath.sliderValue(26, snap: true) == 50)
        #expect(PitchMath.sliderValue(-24, snap: true) == 0)
        #expect(PitchMath.sliderValue(PitchMath.alternative, snap: false) == PitchMath.alternative)
        #expect(PitchMath.isSelected(PitchMath.alternative, PitchMath.alternative))
        #expect(!PitchMath.isSelected(-100, PitchMath.alternative))
        for profile in SoundProfile.allCases {
            #expect(profile.gains.count == SoundProfile.frequencies.count)
            #expect(profile.gains.allSatisfy { abs($0) <= 3 })
        }
        #expect(SoundProfile.frequencies.count == SoundProfile.bandTitles.count)
        let invalid = MixSettings(pitch: 3000, profile: .crisp, intensity: 3, tempo: 4, customGains: [1]).validated()
        #expect(invalid.pitch == 1000 && invalid.intensity == 1 && invalid.tempo == 2)
        #expect(invalid.customGains == nil && invalid.effectiveGains == SoundProfile.crisp.gains)
        let previousData = Data(#"{"pitch":1200,"profile":"warm","intensity":0.5,"volume":0.75,"tempo":1}"#.utf8)
        let loaded = try JSONDecoder().decode(MixSettings.self, from: previousData).validated()
        #expect(loaded.pitch == 1000 && loaded.effectiveGains == SoundProfile.warm.gains.map { $0 * 0.5 })
        let custom = MixSettings(intensity: 0.5, customGains: Array(repeating: -20, count: 10)).validated()
        #expect(custom.effectiveGains == Array(repeating: -6, count: 10))
        let saved = try JSONEncoder().encode(custom)
        #expect((try JSONDecoder().decode(MixSettings.self, from: saved)) == custom)
    }
}
