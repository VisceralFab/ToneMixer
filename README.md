# ToneMixer — macOS audio mixer

**Hear it differently.** CH3 / native macOS prototype, v0.1.0.

ToneMixer explores real-time pitch shifting, reference tuning and perceptual EQ profiles. It has a normal Dock app, a compact menu-bar window and a genuine WidgetKit extension. One selected source is processed at a time; each source remembers its own settings.

## Run on your Mac

1. Extract the entire folder, then double-click `ToneMixer.xcodeproj`. No XcodeGen, CocoaPods or Swift Package dependencies are needed.
2. Use Xcode 26 or newer (Xcode 27 recommended) and select the **ToneMixer** scheme, destination **My Mac**. Deployment target is macOS 14.4; actual Liquid Glass requires macOS 26+.
3. In **Signing & Capabilities** for both `ToneMixer` and `ToneMixerWidgets`, choose your development team. For local testing, use **Sign to Run Locally** if available. The placeholder bundle ID is defined in `Configuration/Base.xcconfig`: replace `com.example.tonemixer` with your own unique ID before App Store Connect distribution. The extension's ID follows automatically.
4. Press **⌘R**. The first launch does not capture audio or alter system settings. The Dock icon opens the full mixer; the waveform icon in the menu bar opens the compact mixer. Closing the main window does not stop the running app.
5. Set your physical output to built-in speakers or wired stereo headphones first, and use a low listening volume. Start a non-DRM test track in a browser or another local player. Select **Desktop** or a running app from the source popover, then click **Turn On** in the toolbar. Grant macOS System Audio Recording permission when prompted. If required, go to System Settings → Privacy & Security → Screen & System Audio Recording (the name may vary with macOS), enable ToneMixer, then quit/relaunch.
6. Try −3 st, then 440 Hz, 432 Hz, and a sound profile. Check the waveform in Audio Source. Use **Turn Off** to restore original routing. If audio is silent or unstable, turn effects off and reopen the app.
7. Optional local-file test: select **Source → Import Audio…**, choose an MP3/WAV/M4A you can lawfully use, and click Play. Tempo is available only in this mode.
8. Widget: after building/running the main app, right-click the desktop → **Edit Widgets**, search ToneMixer, add small or medium. The medium widget has quick actions that open the mixer and set the active profile's pitch or stop processing. No widget runs the audio engine. The widget is intentionally not a live meter and does not start capture.

## What is implemented in source

| Feature | Behavior |
|---|---|
| Desktop mode | Stereo global Core Audio tap, excludes ToneMixer's process from capture |
| Per-app mode | Core Audio process list; groups matching app/helper bundle IDs; handles one chosen source at a time |
| Pitch | Native AVAudioUnitTimePitch, ±12 semitones, rate stays 1 for live capture |
| 440 / 432 | Shared pitch value, exact −31.76665 cents offset from assumed 440 Hz |
| Sound Profiles | Built-in and named EQ presets, ten ±12 dB bands and intensity |
| Profiles | Per-source settings stored locally using Codable and UserDefaults |
| A/B bypass | Disable pitch and EQ while retaining routing and gain; Stop restores routing |
| Local file | Native playback, pitch and independent tempo from 0.5× to 1.5× |
| Main window | Resizable native SwiftUI mixer |
| Menu bar | Compact scrollable panel, shared observable model |
| Widget | Native WidgetKit extension, small launcher and medium quick links |
| Diagnostics | Actual captured peak, frame counters, underruns, sample rate, pitch unit latency |

## Verification status — read before testing

This archive contains a real Xcode project and implementation, **not an already-built or signed Mac application**. The authoring environment was Linux: Swift syntax, Foundation-only model checks, C ring-buffer tests and project/plist structure were checked there. Apple framework type-checking, Xcode build, rendering, permission prompts, live Core Audio routing, DSP quality, widget installation and TestFlight have not been tested on macOS. Initial fixes may be needed after the first Xcode build.

The live engine expects stereo 32-bit floating-point PCM at the output device's nominal sample rate. It reconnects when the selected app's audio processes change and stops if the output device or format changes. ToneMixer processes one source at a time. Desktop includes compatible notifications and calls. The reference tuning readout assumes a 440 Hz source.

There is no Control Center extension in v0.1; desktop widgets use links (not background App Intents) and open the main app. No iOS target was created, because the project is Mac-first. TestFlight needs a valid team, bundle identifiers and successful Apple review.

## Developer checks

```sh
./Scripts/check-models.sh
./Scripts/check-ring.sh
./Scripts/check-macos-build.sh
```

The last command needs Xcode and macOS, builds without signing only to check compilation. For normal Run and widgets, build with signing from Xcode instead.

See `Documentation/ARCHITECTURE.md`, `DESIGN.md`, `Documentation/REFERENCES.md` and `Documentation/TEST_PLAN.md` for design choices, sources, limitations and the on-device checklist. `PRODUCT.md` contains the challenge statement and scope.
