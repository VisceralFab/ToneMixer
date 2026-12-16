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
8. Widgets: after building/running the main app, right-click the desktop → **Edit Widgets** and search for **Pitch & Tuning** (medium) or **Mixer Presets** (small or medium). Pitch and tuning actions open the mixer and adjust the current source; preset links select a built-in profile. Editing and saving profiles stays in the app window. Widgets do not start audio capture. The pitch display uses the shared App Group `8U8G9Z52A7.com.visceral.tm.shared` in both targets. WidgetKit controls refresh timing.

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
| Local Files | Two decks with independent playback, waveform, pitch, tempo (0.5× to 2×) and a crossfader |
| Main window | Resizable native SwiftUI mixer |
| Menu bar | Compact panel with source, bypass, pitch, tuning and preset controls |
| Widget | Native WidgetKit extension with a medium pitch/tuning widget and small or medium preset selector |
| Diagnostics | Actual captured peak, frame counters, underruns, sample rate, pitch unit latency |




### Comparing two tracks

Select **Local Files** and choose a file on each deck. Click or drag on a waveform to seek. Click BPM to set the playback speed, the key to correct original estimates, or the semitone value to enter a precise pitch. Swap exchanges the decks and mirrors the crossfader to preserve the audible balance. **Match BPM** adjusts that deck’s speed to the other track when the target is in range. Start the tracks manually to align the beats. Move the crossfader toward A or B to hear more of that track. Master pitch and EQ affect both decks. Instrument Focus emphasizes selected frequency bands and does not isolate stems.
