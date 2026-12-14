# ToneMixer — macOS audio mixer and pitch shifter

ToneMixer explores real-time pitch shifting, reference tuning and perceptual EQ profiles. It has a normal Dock app, a compact menu-bar window and WidgetKit extension. One selected source is processed at a time, each source remembers its own settings.

## Run on your Mac

1. Extract the entire folder, then double-click `ToneMixer.xcodeproj`. 
2. Use Xcode 26 or newer (Xcode 27 recommended) and select the **ToneMixer** scheme, destination **My Mac**. The deployment target is macOS 26. Use **Product → Test** to run the Swift Testing suite.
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


