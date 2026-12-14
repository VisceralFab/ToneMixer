# Architecture

## Project layout

- `App` composes the window, menu bar, Settings and app delegate.
- `UI/Screens` contains the three surfaces. `UI/Components` contains their shared SwiftUI and AppKit controls.
- `Controller/Managers/MixerManager.swift` coordinates sources, mix settings, playback and diagnostics on the main actor.
- `Entity/Models` owns the data formats, preset recipes and pitch calculations.
- `Services/Audio/Capture` discovers eligible processes and manages the private Core Audio tap, device aggregate and playback lifecycle.
- `Services/Audio/Buffering` connects the capture and render callbacks through a bounded stereo PCM buffer.
- `Services/Audio/Processing` owns the shared pitch, EQ and limiter graph.
- `Services/Audio/Waveform` separates audio-thread peak collection from UI interpolation.
- `Services/Storage` keeps named EQ presets and per-source settings in local UserDefaults.
- `Resources` contains the asset catalog and privacy manifest. `Configuration` contains the build settings, entitlements and Info.plists.
- `ToneMixerWidgets` remains a separate WidgetKit target. It sends deep links to the app through system actions.
- `ToneMixerTests` runs Swift Testing against the app module.

## Audio thread contract

Core Audio calls the producer with interleaved or planar stereo Float32 PCM. The producer copies it into preallocated storage and publishes the write index with release ordering. The engine's render callback acquires that index before reading. It publishes the read index after copying so the producer can safely reuse slots. Each cursor has one writer. Diagnostics use relaxed atomics because their values do not publish audio data. The callbacks allocate no buffers and wait on no locks.

The buffer holds up to 400 ms and primes at 25 ms plus one render request. The consumer trims excessive backlog, restores silence on unavailable frames, and reprimes after an underrun. The waveform tap writes 120 peak bins per second into a preallocated atomic ring. Each bin carries a sequence tag so a UI snapshot can detect an overwritten slot.

Desktop capture excludes ToneMixer's process. Per-app capture uses the selected process IDs. Discovery uses bundle ownership and a bounded Darwin process-info lookup for Safari's WebKit helpers. On stop, Core Audio stops I/O and releases the private aggregate and tap before the playback graph is torn down.

Imported files and live input share the same graph. AVAudioUnitTimePitch controls pitch and local tempo. Ten EQ bands shape the signal, with headroom and an Apple peak limiter for overlapping boosts. The waveform follows the output of the effect chain.

## Apple frameworks

| Framework or module | Responsibility |
| --- | --- |
| SwiftUI | App scenes, controls, waveform rendering and widget views |
| AppKit | macOS integration, running applications, icons and native sliders |
| Observation | Observable mixer state shared by app surfaces |
| Core Audio | Process discovery, capture taps, device routing and PCM buffers |
| AVFAudio | Playback and effect graph |
| Audio Toolbox | Audio Unit configuration and Core Audio types |
| Synchronization | Lock-free SPSC cursor publication and atomic waveform bins |
| Foundation | Persistence, files, timers and URL handling |
| Darwin | Low-level process attribution and PCM math |
| Uniform Type Identifiers | Audio file filtering in the importer |
| WidgetKit and App Intents | Separate widget timeline and quick actions |
| Testing | Swift-native test cases and expectations |

The deployment target is macOS 26. The waveform uses the macOS 27 sendable tap API when available and the AVFAudio tap supported on macOS 26 otherwise. Liquid Glass uses the native style directly. The app preserves its existing sandbox and file access entitlements.
