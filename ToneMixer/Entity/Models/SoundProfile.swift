import Foundation

/// Gentle, experimental EQ recipes; not genre presets or medical settings.
enum SoundProfile: String, CaseIterable, Codable, Identifiable, Sendable {
    case original, bass, vocals, full, instruments, crisp, warm, light, deep, airy, soft, clear
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bass: "Bass Boost"
        case .vocals: "Clear Vocals"
        case .full: "Full Sound"
        case .instruments: "Instrument Focus"
        default: rawValue.capitalized
        }
    }
    var subtitle: String {
        switch self {
        case .bass: "Stronger kick and bass"
        case .vocals: "Speech and vocal presence"
        case .full: "Warm lows and bright highs"
        case .instruments: "Low strings and percussion detail"
        case .original: "Uncoloured sound"
        case .crisp: "Bright & defined"
        case .warm: "Round & mellow"
        case .light: "Less weight"
        case .deep: "Full low end"
        case .airy: "Open & spacious"
        case .soft: "Gentle highs"
        case .clear: "Forward detail"
        }
    }
    static let frequencies: [Float] = [31.5, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let bandTitles = ["31.5", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    static let gainLimits: ClosedRange<Float> = -12...12
    var gains: [Float] {
        switch self {
        case .bass: [2.5, 3, 2, 0, -1, -1.5, -1, 0, 0, 0]
        case .vocals: [-3, -2, -1, -2, -1, 1, 3, 2, 0, 0]
        case .full: [2, 3, 2, 1, 0, 0, 1, 1, 2, 1]
        case .instruments: [0, 1, 2, 1, 0, -2, -2, 1, 3, 2]
        case .original: Array(repeating: 0, count: Self.frequencies.count)
        case .crisp: [-1, -1, -1, -2, -1, 0, 1, 1.5, 2, 1.5]
        case .warm: [1, 1.5, 2, 1.5, 0.5, -0.5, -1, -1, -1.5, -2]
        case .light: [-3, -2.5, -2, -1.5, -1, 0, 0.5, 1, 1, 1]
        case .deep: [3, 2.5, 2, 1, 0, -0.5, -1, -1, -1, -1]
        case .airy: [-2, -1.5, -1, -1, -0.5, 0, 0, 0.5, 1.5, 3]
        case .soft: [0, 0, 0, 0, 0, 0, -1, -2, -3, -2]
        case .clear: [-1, -1, -1, -2, -0.5, 1, 2, 1, 0, 0]
        }
    }
}

struct SavedSoundProfile: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let gains: [Float]
    let intensity: Double
}
