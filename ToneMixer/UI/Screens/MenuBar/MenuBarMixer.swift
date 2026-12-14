import SwiftUI
import AppKit

struct MenuBarMixer: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("ToneMixer").font(.headline)
                Spacer()
                Button("Open Mixer", systemImage: "macwindow") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let url = URL(string: "tonemixer://open") { NSWorkspace.shared.open(url) }
                }
                .labelStyle(.iconOnly).modifier(GlassAction()).help("Open full mixer")
                MixerPowerButton()
                    .labelStyle(.iconOnly).modifier(GlassAction(prominent: mixer.isPowered))
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(spacing: 14) {
                    MixerSection(title: "Audio Source") {
                        VStack(spacing: 10) {
                            SourceSelector()
                            Divider()
                            SourceSignal()
                        }
                    }
                    MixerSection(title: "Pitch") { PitchControls() }
                    MixerSection(title: "Reference Tuning") { ReferenceTuningControls() }
                    MixerSection(title: "Equalizer") { SoundProfileControls(compact: true) }
                }
                .padding(12)
            }
            .frame(height: 520)
            Divider()
            HStack {
                Button("Reset Effects", systemImage: "arrow.counterclockwise") { mixer.reset() }
                    .buttonStyle(.borderless)
                Spacer()
                Menu {
                    Button("Quit ToneMixer") { mixer.stop(); NSApp.terminate(nil) }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("More actions")
            }
            .padding(12)
        }
        .frame(width: 365)
    }
}
