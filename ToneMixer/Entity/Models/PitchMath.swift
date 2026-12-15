import Foundation

/// Cents are the single source of truth for both tuning shortcuts and the slider.
enum PitchMath {
    static let limits = -1000.0...1000.0
    static let guideStep = 50.0
    static let alternative = 1200 * log2(432.0 / 440.0)
    static func clamp(_ cents: Double) -> Double {
        guard cents.isFinite else { return 0 }
        return min(limits.upperBound, max(limits.lowerBound, cents))
    }
    static func reference(_ cents: Double) -> Double { 440 * pow(2, cents / 1200) }
    static func pitch(forReference hertz: Double) -> Double? {
        guard hertz.isFinite, hertz > 0 else { return nil }
        let cents = 1200 * log2(hertz / 440)
        guard limits.contains(cents) else { return nil }
        return cents
    }
    static func isSelected(_ value: Double, _ target: Double) -> Bool { abs(value - target) < 0.015 }
    static func sliderValue(_ cents: Double, snap: Bool) -> Double {
        let value = clamp(cents)
        return snap ? (value / guideStep).rounded() * guideStep : value
    }
}
