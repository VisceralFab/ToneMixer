# On-device test plan

Run in sequence. Keep system volume low, and start with built-in speakers or wired stereo headphones. Do not test capture with an important call in progress.

| Test | Expected result |
|---|---|
| 1. Xcode build | App target builds and embeds ToneMixerWidgets.appex. Resolve any SDK/compiler errors before running. |
| 2. UI launch | Main window appears; menu bar icon visible. No audio capture until Start. |
| 3. Pitch math | Click 432; slider shows −0.318 st / −31.77 cents, equivalent A4 432. Click 440; zero. Custom adjustment clears both selections. |
| 4. Local file | Import a lawful test file. Play, pitch −3/+3, change tempo and profile. Stop restores silence. |
| 5. Desktop routing | Play a non-protected test clip. Select Desktop; grant system audio permission; Start. Input peak/counters update, no doubled sound. Pitch slider affects all tapped audio. Stop restores original. |
| 6. Per-app routing | Play two distinct sources at once. Select one app; Start and shift −3 st. The other should be unchanged. Stop restores original. Test browser helpers separately. |
| 7. Persistence | Set different profiles for Desktop and a browser; switch between them and relaunch. Profiles should be recalled by bundle identity. |
| 8. Menu bar | Change pitch in panel, confirm same value in main window. Close main window, panel remains usable. Open Mixer brings main window back. |
| 9. Widget | Add small and medium. Small opens window; medium 432/440/+/- opens and changes current profile. Stop opens and stops capture. No action auto-starts capture. |
| 10. Route changes | Change output device while processing: capture should stop and ask to restart. Test quitting, cancellation, source process exit, permission denied and silent sources. |
| 11. Sound quality | Listen for clicks, echo, dropouts, delay and artifacts. Check received/dropped/underrun counters. Measure actual end-to-end delay separately (DSP latency display alone is not sufficient). |
| 12. Accessibility | Resize, test light/dark, Increase Contrast, Reduce Transparency, VoiceOver and keyboard navigation on macOS. |
| 13. Distribution | Set team and unique bundle IDs, archive, validate and upload External TestFlight. Test on a separate Mac, including authorization. |

## Known limitations to validate

- No complete macOS build/run was possible during source generation. Apple framework availability and Swift 6 concurrency diagnostics still need confirmation in Xcode. If a compiler reports isolation around a native callback, inspect the exact diagnostic rather than broadly disabling isolation.
- The global path can include alerts and calls. Do not use in a critical audio session.
- Stereo-only native tap path, matching sample rate; Bluetooth and unusual hardware are not confirmed.
- Some streaming/protected content or helper processes may not be capturable. No DRM bypass is attempted.
- Output can be muted if permission, device or graph setup fails; press Stop/quit and check system audio. An active silent app is not necessarily a permission failure.
- No claimed near-zero latency; monitor buffer counters. This is a first architecture, not a production-grade realtime mixer.
