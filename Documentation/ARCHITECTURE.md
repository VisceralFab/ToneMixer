# Architecture

```text
Main Window / MenuBarExtra
       ↓           ↓
       MixerModel (@MainActor, @Observable)
          ├── ProfileStore (local Codable JSON)
          ├── SourceDiscovery (AppKit + Core Audio)
          └── LiveAudioService
                ├── ProcessTap → private aggregate → HAL IOProc
                │      ↓
                │    PCMQueue.c (preallocated SPSC stereo ring buffer)
                │      ↓
                │    AVAudioSourceNode
                └── AVAudioPlayerNode (imported file alternative)
                       ↓
                     AudioGraph
                       ├── AVAudioUnitTimePitch
                       ├── AVAudioUnitEQ
                       └── mainMixerNode → physical output

WidgetKit extension → tonemixer:// deep links → MixerModel.handle
```

## Files and responsibilities

- `App/` contains the scenes and native application delegate.
- `Models/` contains the source identity, mix parameters and pitch math, independently testable except the macOS source descriptor.
- `Services/Audio/` contains HAL discovery, private tap lifecycle, native DSP graph and the callback bridge.
- `Services/Storage/` persists source settings without a database.
- `Features/Mixer/` owns state and the main window; `Features/MenuBar/` owns the compact surface; `Features/Shared/` holds reusable controls; `Features/Settings/` contains permission and emergency-stop guidance.
- `ToneMixerWidgets/` is a separate extension target. It never imports AppKit or the audio service.
- `Configuration/` contains the entitlements, Info.plists, bridging header and shared build settings.

## Audio processing

The global tap excludes the HAL object of the host app. A per-app tap includes only the selected source's process object IDs, grouped heuristically by bundle ID. The output engine starts silent first so the host can resolve its own HAL object and avoid feedback; no capture begins until the user presses Start. The tap is private and `mutedWhenTapped`; the IOProc copies PCM into a preallocated C11 ring and zeros the aggregate's own output. The AVAudioSourceNode consumes the PCM and feeds Apple DSP units, then the regular default output. Physical output and aggregate are tied to the same output device, with tap drift compensation. The ring is intentionally bounded; it can drop or pad frames under clock or scheduling stress, so the first prototype is not guaranteed glitch-free or low latency. The target prefill is 25 ms; actual overall delay includes the device and DSP. UI updates only on the main actor. The only `@unchecked Sendable` class wraps a fixed pointer to the audited single-producer/single-consumer C buffer; callbacks hold it alive until teardown. No allocation, locks, UI, recording or logging in the C callbacks.

Teardown stops HAL I/O, destroys the callback, aggregate and tap, then stops the DSP graph. Source discovery runs every 0.5 seconds and reconnects when the selected app changes its audio processes. A device or format change stops capture. Direct bundle matches identify apps and conventional helpers. Safari's WebKit helpers are resolved by matching a unique resource coalition through Darwin process info when the OS exposes it.

## Pitch and EQ

Cents are authoritative. `1200 * log2(432.0 / 440.0)` is the 432 Hz shortcut, assuming the original is tuned to 440 Hz. The live rate is always 1; changing the speed of a continuously generated external stream would underflow or build unbounded delay. Local playback has source access and can change rate.

EQ uses ten one-octave parametric bands and an intensity control. The graph reserves headroom for the largest boost and runs a peak limiter for overlapping boosts. A post-effect tap fills a bounded in-memory history of peaks, and the display interpolates a delayed read head between deliveries. Named EQ presets are stored separately from each source's last mixer settings.

## Distribution

App Sandbox and user-selected-file read permission are enabled. `NSAudioCaptureUsageDescription` explains capture, and audio-input entitlement is included based on public examples. Permission and sandbox behavior require hardware testing. Bundle IDs are placeholders. Widget links avoid the need for App Groups in this initial version. A future AppIntent/control implementation could use shared state and a background-capable host, but would need separate signing and runtime validation. For TestFlight choose a valid team, archive signed Release and complete external beta review.
