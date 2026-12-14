import SwiftUI
import AppKit

struct MixerSettingsView: View {
    @Environment(MixerManager.self) private var mixer
    var body: some View {
        Form {
            Section("Audio access") {
                Text("ToneMixer needs System Audio Recording permission to process other apps. Imported files do not require capture permission.")
                    .foregroundStyle(.secondary)
                Button("Open Privacy & Security") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") { NSWorkspace.shared.open(url) }
                }
            }
            Section("Processing") {
                LabeledContent("Scope", value: "One source at a time")
                LabeledContent("Engine", value: "Core Audio · AVFAudio")
                LabeledContent("Storage", value: "On-device profiles")
                Text("Stereo prototype. Stop before changing output devices. Use a comfortable listening level; EQ presets are experimental.").foregroundStyle(.secondary)
            }
            Section("Widgets") {
                Text("Add ToneMixer from Edit Widgets on your desktop. Quick actions open the app and adjust the selected profile. Start effects manually.").foregroundStyle(.secondary)
            }
            Section("Emergency stop") {
                Button("Restore Original Routing", role: .destructive) { mixer.stop() }
            }
        }.formStyle(.grouped).frame(width: 465, height: 430)
    }
}
