import SwiftUI

struct SourceSignal: View {
    @Environment(MixerManager.self) private var mixer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(mixer.statusText)
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle("Bypass effects", isOn: Binding(get: { mixer.bypass }, set: mixer.setBypass))
                    .toggleStyle(.switch).controlSize(.small).disabled(!mixer.isRunning)
                    .help("Compare with the original sound.")
            }
            TimelineView(.animation(minimumInterval: reduceMotion ? 0.20 : 1.0 / 60, paused: !mixer.isRunning)) { _ in
                let samples = mixer.isRunning ? mixer.waveform : []
                Canvas { context, size in
                    let center = size.height / 2
                    let baseline = Path { path in
                        path.move(to: CGPoint(x: 0, y: center))
                        path.addLine(to: CGPoint(x: size.width, y: center))
                    }
                    context.stroke(baseline, with: .color(.secondary.opacity(0.20)), lineWidth: 1)
                    guard samples.count > 1 else { return }
                    let barCount = max(2, Int(size.width / 3))
                    let step = size.width / CGFloat(barCount)
                    var outer = Path()
                    var inner = Path()
                    for index in 0..<barCount {
                        let progress = (Double(index) + 0.5) / Double(barCount)
                        let offset = progress * Double(samples.count - 1)
                        let left = Int(offset)
                        let right = min(left + 1, samples.count - 1)
                        let fraction = Float(offset - Double(left))
                        let peak = samples[left] + (samples[right] - samples[left]) * fraction
                        let neighbor = (samples[max(0, left - 1)] + samples[min(samples.count - 1, right + 1)]) / 2
                        let level = max(0, peak * 0.65 + neighbor * 0.35)
                        guard level > 0.0005 else { continue }
                        let taper = pow(sin(.pi * progress), 0.65)
                        let x = (CGFloat(index) + 0.5) * step
                        let amplitude = CGFloat(pow(level, 0.35) * Float(taper)) * (center - 2)
                        outer.move(to: CGPoint(x: x, y: center - amplitude))
                        outer.addLine(to: CGPoint(x: x, y: center + amplitude))
                        inner.move(to: CGPoint(x: x, y: center - amplitude * 0.56))
                        inner.addLine(to: CGPoint(x: x, y: center + amplitude * 0.56))
                    }
                    let stroke = StrokeStyle(lineWidth: 1, lineCap: .round)
                    context.stroke(outer, with: .color(.accentColor.opacity(0.35)), style: stroke)
                    context.stroke(inner, with: .color(.accentColor.opacity(0.8)), style: stroke)
                }
            }
            .frame(height: 52)
            .accessibilityHidden(true)

            if mixer.isLocal {
                HStack {
                    Slider(value: Binding(get: { mixer.settings.tempo }, set: mixer.setTempo), in: 0.5...1.5) {
                        Text("Tempo")
                    }
                    Text("\(mixer.settings.tempo, specifier: "%.2f")×").font(.caption.monospacedDigit())
                }
                .disabled(mixer.bypass)
            }
            if let message = mixer.message {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }
}

struct MixerPowerButton: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        Button(
            mixer.isStarting ? "Cancel connection" : mixer.isPowered ? "Turn Off" : "Turn On",
            systemImage: "power"
        ) {
            mixer.togglePlayback()
        }
        .accessibilityValue(mixer.isStarting ? "Connecting" : mixer.isPowered ? "On" : "Off")
        .help(mixer.isPowered ? "Turn off audio processing" : "Turn on audio processing")
        .disabled(!mixer.canStart && !mixer.isPowered)
    }
}
