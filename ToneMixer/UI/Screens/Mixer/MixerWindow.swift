import SwiftUI

struct MixerWindow: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                MixerSection(title: "Audio Source") {
                    VStack(alignment: .leading, spacing: 10) {
                        SourceSelector()
                        Divider()
                        SourceSignal()
                    }
                }
                HStack(alignment: .top, spacing: 14) {
                    MixerSection(title: "Pitch") { PitchControls() }
                    MixerSection(title: "Reference Tuning") { ReferenceTuningControls() }
                        .frame(width: 245)
                }
                MixerSection(title: "Equalizer") { SoundProfileControls() }

                if mixer.isRunning && !mixer.isLocal {
                    DisclosureGroup("Audio diagnostics") {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Sample rate: \(mixer.sampleRate, specifier: "%.0f") Hz")
                            Text("Frames received: \(mixer.received)")
                            Text("Dropped frames: \(mixer.dropped) · underruns: \(mixer.underruns)")
                            Text("Pitch unit reported latency: \(mixer.dspLatency * 1000, specifier: "%.1f") ms")
                        }
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                MixerPowerButton()
                    .modifier(GlassAction(prominent: mixer.isPowered))
            }
        }
    }
}
