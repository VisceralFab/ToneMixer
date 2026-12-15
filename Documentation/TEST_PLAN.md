# On-device test plan

Run in sequence. Keep system volume low, and start with built-in speakers or wired stereo headphones. Do not test capture with an important call in progress.

| Test | Expected result |
|---|---|
| 1. Xcode build | App target builds and embeds ToneMixerWidgets.appex. Resolve any SDK/compiler errors before running. |
| 2. UI launch | Main window appears; menu bar icon visible. No audio capture until Start. |
| 3. Pitch math | Click 432; slider shows −0.318 st / −31.77 cents, equivalent A4 432. Click 440; zero. Custom adjustment clears both selections. |
| 4. Local file | Import a lawful test file. Play, pitch −3/+3, change tempo and profile. Stop restores silence. |
| 5. Desktop routing | Play a non-protected test clip. Select Desktop; grant system audio permission; Start. Input peak/counters update, no doubled sound. Pitch slider affects all tapped audio. Stop restores original. |
| 6. Per-app routing | Play two distinct sources. Select one app; only that app should be muted at its direct hardware path and re-rendered with effects. Other apps remain unchanged. Stop restores the selected app's original output. Test browser helpers separately. |
| 7. Persistence | Set different profiles for Desktop and a browser; switch between them and relaunch. Profiles should be recalled by bundle identity. |
| 8. Menu bar | Change source, bypass, pitch, tuning and preset in the compact panel; confirm shared settings in the app window. Close main window and confirm the panel remains usable. |
| 9. Widget | Add **Mixer Presets** (small) and **Pitch & Tuning** (medium) independently. Verify each built-in preset and pitch/tuning link opens the app and updates the current source. No action auto-starts capture. |
| 10. Route changes | Change output device while processing: capture should stop and ask to restart. Test quitting, cancellation, source process exit, permission denied and silent sources. |
| 11. Desktop capture client | With Discord/OBS desktop audio capture, compare the received mix to local playback. Test desktop capture and app/window capture separately; these clients own their capture configuration, so report which path still contains a dry copy. |
| 12. Voice-call feedback | Use a second account to test incoming voice while sharing Desktop and while sharing the selected app. Confirm that incoming voices are not sent back to participants. Test with headphones to separate acoustic mic pickup from digital recapture. |
| 13. Sound quality | Listen for clicks, echo, dropouts, delay and artifacts. Check received/dropped/underrun counters. Measure actual end-to-end delay separately (DSP latency display alone is not sufficient). |
| 14. Accessibility | Resize, test light/dark, Increase Contrast, Reduce Transparency, VoiceOver and keyboard navigation on macOS. |
| 15. Distribution | Set team and unique bundle IDs, archive, validate and upload External TestFlight. Test on a separate Mac, including authorization. |

## Known limitations to validate

- The current Xcode Debug build succeeds and the 5 existing Swift Testing cases pass. Live Core Audio listening and Discord/OBS desktop-versus-app sharing remain manual acceptance tests and have not been verified by the unit suite.
- The global path includes all captured output except ToneMixer itself. It can include alerts and call audio.
- App audio captured independently by another process may not observe the tap's hardware mute. A true cross-process replacement requires cooperation from the source or capture client, or a separately selected audio endpoint.
- Stereo-only native tap path, matching sample rate; Bluetooth and unusual hardware are not confirmed.
- Some streaming/protected content or helper processes may not be capturable. No DRM bypass is attempted.
- Output can be muted if permission, device or graph setup fails; press Stop/quit and check system audio. An active silent app is not necessarily a permission failure.
- No claimed near-zero latency; monitor buffer counters. This is a first architecture, not a production-grade realtime mixer.
