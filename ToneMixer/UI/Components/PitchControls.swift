import AppKit
import SwiftUI

struct PitchControls: View {
    @Environment(MixerManager.self) private var mixer
    @AppStorage("tone.pitchSnap") private var snapPitch = false
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 9 : 14) {
            NumericControl(title: "Semitones", value: mixer.settings.pitch / 100,
                           limits: -10...10, unit: "semitones", size: 28) {
                mixer.setPitch($0 * 100)
            }
            .frame(maxWidth: .infinity)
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

            HStack(spacing: compact ? 6 : 10) {
                Spacer(minLength: 0)
                Button("−1 st") { mixer.setPitch(mixer.settings.pitch - 100) }
                    .help("Lower by one semitone")
                Button("−0.5 st") { mixer.setPitch(mixer.settings.pitch - 50) }
                    .help("Lower by half a semitone")
                Button("Restore pitch", systemImage: "arrow.counterclockwise") { mixer.setPitch(0) }
                    .labelStyle(.iconOnly).help("Restore original pitch")
                Button("+0.5 st") { mixer.setPitch(mixer.settings.pitch + 50) }
                    .help("Raise by half a semitone")
                Button("+1 st") { mixer.setPitch(mixer.settings.pitch + 100) }
                    .help("Raise by one semitone")
                Spacer(minLength: 0)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Toggle("Snap slider to ½ semitone", isOn: $snapPitch)
                .toggleStyle(.switch).controlSize(.small)
                .padding(.top, compact ? 4 : 10)
                .help("Shows ½-semitone tick marks. Reference tuning and fine adjustments keep their exact values.")
        }
        .frame(maxWidth: compact ? .infinity : nil)
        .disabled(mixer.bypass)
    }
}

struct ReferenceTuningControls: View {
    var compact = false
    @Environment(MixerManager.self) private var mixer
    @State private var editingFrequency = false
    @State private var frequencyInput = ""

    var body: some View {
        VStack(spacing: compact ? 16 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Button {
                    frequencyInput = String(format: "%.2f", PitchMath.reference(mixer.settings.pitch))
                    editingFrequency = true
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(PitchMath.reference(mixer.settings.pitch), format: .number.precision(.fractionLength(2)))
                            .font(.system(size: compact ? 34 : 48, weight: .semibold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "pencil")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Click to enter a custom reference frequency")
                .popover(isPresented: $editingFrequency, arrowEdge: .bottom) {
                    frequencyEditor
                }
                Text("Hz").font(compact ? .body : .title3).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            if !compact { Spacer(minLength: 0) }
            HStack(spacing: 12) {
                tuningButton("440 Hz", target: 0)
                tuningButton("432 Hz", target: PitchMath.alternative)
            }
            .frame(maxWidth: .infinity)
            .controlSize(.large)
            if !compact { Spacer(minLength: 0) }
            Text("Equivalent A4 if the source is tuned to 440 Hz.")
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxHeight: .infinity)
        .disabled(mixer.bypass)
    }

    private var frequencyEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reference frequency").font(.headline)
            HStack(spacing: 8) {
                TextField("A4 in Hz", text: $frequencyInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 105)
                    .onSubmit(applyFrequency)
                Text("Hz").foregroundStyle(.secondary)
            }
            Text("Allowed range: \(PitchMath.reference(PitchMath.limits.lowerBound), format: .number.precision(.fractionLength(1)))–\(PitchMath.reference(PitchMath.limits.upperBound), format: .number.precision(.fractionLength(1))) Hz")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { editingFrequency = false }
                    .keyboardShortcut(.cancelAction)
                Button("Set", action: applyFrequency)
                    .keyboardShortcut(.defaultAction)
                    .disabled(enteredPitch == nil)
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private var enteredPitch: Double? {
        PitchMath.pitch(forReference: Double(frequencyInput.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")) ?? .nan)
    }

    private func applyFrequency() {
        guard let pitch = enteredPitch else { return }
        mixer.setPitch(pitch)
        editingFrequency = false
    }

    private func tuningButton(_ title: String, target: Double) -> some View {
        let selected = PitchMath.isSelected(mixer.settings.pitch, target)
        return Group {
            if selected {
                Button { mixer.setPitch(target) } label: {
                    Label(title, systemImage: "checkmark").frame(maxWidth: .infinity).padding(.vertical, compact ? 0 : 3)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button { mixer.setPitch(target) } label: {
                    Text(title).frame(maxWidth: .infinity).padding(.vertical, compact ? 0 : 3)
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

struct NumericControl: View {
    let title: String
    let value: Double
    let limits: ClosedRange<Double>
    let unit: String
    var size: CGFloat = 18
    let commit: (Double) -> Void
    @State private var draft = ""
    @State private var editing = false
    @FocusState private var focused: Bool

    private var number: Double? {
        let cleaned = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-")
        guard let parsed = Double(cleaned), limits.contains(parsed) else { return nil }
        return parsed
    }

    var body: some View {
        Button {
            draft = value.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
            editing = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value, format: .number.precision(.fractionLength(unit == "BPM" ? 1 : 2)))
                    .font(.system(size: size, weight: .semibold)).monospacedDigit()
                Text(unit).foregroundStyle(.secondary)
                Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Edit \(title)")
        .popover(isPresented: $editing) {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.headline)
                TextField(unit, text: $draft).focused($focused).onSubmit(save)
                Text("\(limits.lowerBound, specifier: "%.2f") – \(limits.upperBound, specifier: "%.2f") \(unit)")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Cancel") { editing = false }.keyboardShortcut(.cancelAction)
                    Button("Set", action: save).keyboardShortcut(.defaultAction).disabled(number == nil)
                }
            }
            .padding().frame(width: 240).onAppear { focused = true }
        }
    }

    private func save() {
        guard let number else { return }
        commit(number)
        editing = false
    }
}
