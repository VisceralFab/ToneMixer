import SwiftUI

struct MixerWindow: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        GeometryReader { proxy in
            let margin = min(72, max(20, proxy.size.width * 0.035))
            let extra = max(0, proxy.size.height - 820)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    MixerSection(title: "Audio Source") {
                        VStack(alignment: .leading, spacing: 16) {
                            SourceSelector()
                            Divider()
                            if mixer.isLocal {
                                LocalMixer(waveHeight: min(250, 88 + extra * 0.48))
                            } else {
                                SourceSignal(waveHeight: min(190, 52 + extra * 0.35))
                            }
                        }
                    }
                    if !mixer.isLocal {
                        HStack(alignment: .top, spacing: 18) {
                            MixerSection(title: "Pitch") { PitchControls() }
                            MixerSection(title: "Reference Tuning") { ReferenceTuningControls() }
                                .frame(width: max(264, (proxy.size.width - 2 * margin) * 0.32))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    MixerSection(title: "Equalizer") {
                        SoundProfileControls(faderHeight: min(210, 74 + extra * 0.35))
                    }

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
                .padding(.horizontal, margin)
                .padding(.vertical, 20)
            }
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
