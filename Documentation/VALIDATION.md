# Validation

On macOS 27.2.1 (Apple silicon), the Swift implementation was compared with the original C before removing the bridge.

- The 48 kHz, 256-frame comparison produced identical PCM and diagnostics across 10,000 simulated callback cycles, including deliberate bursts and gaps. Each implementation received 3,355,648 frames, dropped 902,320 under those synthetic conditions and reported 79 underruns.
- The waveform produced identical snapshots across 1,000 deliveries. The 25 ms target prefill, 400 ms capacity and backlog trimming policy remained the same.
- In three optimized microbenchmark runs, a 256-frame write plus read averaged 0.26–0.39 µs in C and 0.43–0.47 µs in Swift. This measures callback work in a synthetic loop. It does not measure device-to-speaker latency.
- The equivalent 48 kHz local playback test, with alternate tuning, EQ and tempo enabled, produced the same processed peak and pitch-unit-reported latency in both versions (90.07 ms). This is the pitch unit's own report.
- A signed App Sandbox harness switched Safari → Desktop → Safari with a local Safari track in both implementations. Each connection delivered PCM and a waveform with zero observed underruns, drops or invalid layouts. The pitch unit reported 85.33 ms in each live run. This short run did not measure long-session behavior or acoustic round-trip latency.
- Xcode built the hybrid migration, the bridge-free project and the reorganized project. The final Swift Testing suite passed all six cases, including cross-layout routing, overflow, underruns, concurrent producer/consumer execution, waveform wrapping and settings migration.
- The app and WidgetKit extension retain separate Xcode targets, and macOS 26.0 is the deployment target. Runtime validation used macOS 27.2.1.
