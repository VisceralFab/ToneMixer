import SwiftUI
import AppKit

@main @MainActor
struct ToneMixerApp: App {
    @State private var mixer = MixerManager()
    @NSApplicationDelegateAdaptor(ToneAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("ToneMixer", id: "mixer") {
            MixerWindow()
                .environment(mixer)
                .frame(minWidth: 860, minHeight: 620)
                .onAppear {
                    mixer.startMonitoring()
                    appDelegate.onQuit = { mixer.stop() }
                }
                .onOpenURL { mixer.handle($0) }
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1060, height: 840)
        .handlesExternalEvents(matching: ["*"])
        .commands {
            CommandMenu("Audio") {
                Button(mixer.isPowered ? "Stop Audio" : "Start Audio") { mixer.togglePlayback() }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                    .disabled(!mixer.canStart && !mixer.isPowered)
                Button("Reset Effects") { mixer.reset() }.keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Bypass Effects") { mixer.setBypass(!mixer.bypass) }.keyboardShortcut("b", modifiers: [.command, .shift])
            }
        }
        MenuBarExtra {
            MenuBarMixer()
                .environment(mixer)
                .onAppear { mixer.startMonitoring(); appDelegate.onQuit = { mixer.stop() } }
        } label: {
            Label("ToneMixer", systemImage: mixer.isRunning ? "waveform.circle.fill" : "waveform.circle")
        }
        .menuBarExtraStyle(.window)
        Settings { MixerSettingsView().environment(mixer) }
    }
}
