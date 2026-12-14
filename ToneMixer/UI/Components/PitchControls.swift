import AppKit
import SwiftUI

struct PitchControls: View {
    @Environment(MixerManager.self) private var mixer
    @AppStorage("tone.pitchSnap") private var snapPitch = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(mixer.settings.pitch / 100, format: .number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))
                    .font(.system(size: 28, weight: .semibold)).monospacedDigit()
                Text("semitones").foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button("Reset pitch", systemImage: "arrow.counterclockwise") { mixer.setPitch(0) }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                    .help("Restore original pitch")
            }
            NativeAudioSlider(
                value: Binding(
                    get: { mixer.settings.pitch / 100 },
                    set: { mixer.setPitch(PitchMath.sliderValue($0 * 100, snap: snapPitch)) }
                ),
                range: (PitchMath.limits.lowerBound / 100)...(PitchMath.limits.upperBound / 100),
                label: "Pitch in semitones",
                tickCount: snapPitch ? Int((PitchMath.limits.upperBound - PitchMath.limits.lowerBound) / PitchMath.guideStep) + 1 : 0
            )
            .frame(height: snapPitch ? 26 : 20)
            HStack {
                Text("−10")
                Spacer()
                Text("0")
                Spacer()
                Text("+10")
            }
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            .accessibilityHidden(true)

            HStack {
                Button("−1 st") { mixer.setPitch(mixer.settings.pitch - 100) }
                    .help("Lower by one semitone")
                Button("−10¢") { mixer.setPitch(mixer.settings.pitch - 10) }
                    .help("Lower by ten cents")
                Button("+10¢") { mixer.setPitch(mixer.settings.pitch + 10) }
                    .help("Raise by ten cents")
                Button("+1 st") { mixer.setPitch(mixer.settings.pitch + 100) }
                    .help("Raise by one semitone")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Toggle("Snap slider to ½ semitone", isOn: $snapPitch)
                .toggleStyle(.switch).controlSize(.small)
                .help("Shows ½-semitone tick marks. Reference tuning and fine adjustments keep their exact values.")
        }
        .disabled(mixer.bypass)
    }
}

struct ReferenceTuningControls: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(PitchMath.reference(mixer.settings.pitch), format: .number.precision(.fractionLength(2)))
                    .font(.system(size: 28, weight: .semibold)).monospacedDigit()
                    .fixedSize()
                Text("Hz").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                tuningButton("440 Hz", target: 0)
                tuningButton("432 Hz", target: PitchMath.alternative)
            }
            Text("Equivalent A4 if the source is tuned to 440 Hz.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(mixer.bypass)
    }

    private func tuningButton(_ title: String, target: Double) -> some View {
        let selected = PitchMath.isSelected(mixer.settings.pitch, target)
        return Group {
            if selected {
                Button { mixer.setPitch(target) } label: {
                    Label(title, systemImage: "checkmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button { mixer.setPitch(target) } label: {
                    Text(title).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// AppKit provides native tick marks and vertical faders while retaining keyboard access.
struct NativeAudioSlider: NSViewRepresentable {
    @Environment(\.isEnabled) private var enabled
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    var tickCount = 0
    var vertical = false

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSSlider {
        let slider = GuidedSlider()
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.change(_:))
        slider.isContinuous = true
        slider.isVertical = vertical
        slider.tickMarkPosition = vertical ? .trailing : .below
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.value = $value
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.numberOfTickMarks = tickCount
        slider.doubleValue = value
        slider.isEnabled = enabled
        slider.setAccessibilityLabel(label)
    }

    @MainActor
    final class Coordinator: NSObject {
        var value: Binding<Double>?

        @objc func change(_ sender: NSSlider) {
            guard let value else { return }
            value.wrappedValue = sender.doubleValue
            sender.doubleValue = value.wrappedValue
        }
    }

    private final class GuidedSlider: NSSlider {
        override func keyDown(with event: NSEvent) {
            guard numberOfTickMarks > 1, !isVertical else { super.keyDown(with: event); return }
            let step = (maxValue - minValue) / Double(numberOfTickMarks - 1)
            let position = (doubleValue - minValue) / step
            let next: Double
            switch event.specialKey {
            case .leftArrow, .downArrow: next = ceil(position - 0.000001) - 1
            case .rightArrow, .upArrow: next = floor(position + 0.000001) + 1
            default: super.keyDown(with: event); return
            }
            doubleValue = min(maxValue, max(minValue, minValue + next * step))
            sendAction(action, to: target)
        }
    }
}
