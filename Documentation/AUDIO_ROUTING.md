# Audio routing and capture limits

## Current signal path

Live capture currently follows this path:

```text
source process(es)
    ├─ Core Audio Process Tap ─ private aggregate input ─ bounded PCM FIFO
    │                                                 └─ AVAudioEngine pitch/EQ/limiter
    │                                                      └─ selected hardware output
    └─ muted direct hardware output while the tap exists
```

Desktop mode uses a stereo global tap, excluding ToneMixer itself. Per-App mode uses a stereo mixdown tap over the selected app's Core Audio process objects. The tap is attached as an input of a private aggregate device. Its callback copies input into the preallocated FIFO and clears the aggregate device's output buffers; the wet signal is rendered by AVAudioEngine. ToneMixer now pins that engine's output unit to the same hardware device used when the tap starts. It does not change the Mac's default output device.

The app uses `.muted` because Apple defines it as capturing the tap while sending no audio from the tapped process to audio hardware. This prevents a second *local hardware playback* path. It is not a switch for other applications' capture APIs. Apple documents a tap as an input stream containing selected process output; it does not expose a way to inject processed PCM back into the original process or give ToneMixer's output the source process identity.

## What can and cannot be guaranteed

| Scenario | Current public-API guarantee |
|---|---|
| Original source to speakers while ToneMixer is stopped | Yes. Destroying the tap restores the source's normal hardware output. |
| Desktop mode local listening | Intended to play the wet system mix once. ToneMixer is excluded from its own tap. Verify with a physical listening test on each supported output route. |
| Per-App local listening | Intended to replace the selected process's direct hardware contribution with the wet render. Unselected apps continue using their normal route. |
| Capture of the hardware/system mix by another app | It may receive ToneMixer's wet hardware output once, depending on how that app captures audio. The tap API does not control that app's capture source. |
| Capture of the selected app/process by another app | Not guaranteed to be replaced. A capture client that reads the process stream independently can observe it separately from ToneMixer's hardware output. |
| Discord app/window share audio | ToneMixer cannot set Discord's `SCStream` content filter or audio-capture configuration. Discord owns that stream and its choice to capture an app or a desktop mix. |
| Incoming call voice exclusion from a share | Cannot be guaranteed when the call app's own output is tapped and re-rendered under ToneMixer's process identity. The call app may no longer recognize that audio as its own for echo/self-capture exclusion. Acoustic microphone pickup is a separate path and should be tested with headphones. |

ScreenCaptureKit makes this boundary explicit: the application creating an `SCStream` supplies its own content filter and `capturesAudio` configuration. ToneMixer cannot modify another process's `SCStream` or ask Discord/OBS to replace a selected process's audio with ToneMixer's output. No app-specific blacklist can solve that general ownership boundary.

## Alternatives

| Architecture | Feasibility and trade-offs |
|---|---|
| Core Audio Process Tap + AVAudioEngine (current) | Public Apple APIs; works without an added driver and keeps the original per-app routing model. Adds the FIFO target buffer plus DSP/device latency. Replaces direct hardware playback, not the stream seen by every independent capture client. |
| ScreenCaptureKit in ToneMixer | Public API for ToneMixer to capture a selected display, app, or window and its audio. It cannot change a different app's capture session. Replacing the current tap path with it would not give ToneMixer ownership of Discord/OBS routing. |
| ToneMixer-owned aggregate device | Public Core Audio can combine devices and taps. It is useful inside ToneMixer's capture graph but does not, by itself, insert ToneMixer into other apps' output routes or make their capture clients choose the wet stream. Automatically changing the user's system output would be a global routing change and still would not govern app-specific capture. |
| Optional virtual audio endpoint | A virtual device can give other apps an explicit source to select. Apple's current AudioDriverKit guide says AudioDriverKit supports physical devices and recommends an Audio Server Driver Plug-in for virtual devices. Apple's virtual-device sample is C and installs under `/Library/Audio/Plug-Ins/HAL`, outside ToneMixer's app container. The DriverKit sample requires a separate app ID, provisioning and DriverKit/system-extension entitlements; entitlement approval and TestFlight/App Store acceptance would need to be checked for a concrete design. This conflicts with the current Swift-only, sandboxed-app/no-driver constraints and adds installation and user configuration. It still cannot change Discord's private capture settings. A virtual microphone could be selected in Discord while disabling shared-app audio, but it is a separate opt-in streaming workflow, not transparent replacement. |
| Third-party loopback device | Products such as Loopback and BlackHole demonstrate practical inter-app routing. They install or depend on a virtual audio driver, require the user to route audio through that endpoint, and can add buffering/resampling latency. Making one mandatory conflicts with the current no-dependency and low-configuration goals. |
| Source-app Audio Unit/plugin | An effect hosted by the source can preserve in-process playback identity. It is not a general option for arbitrary apps such as browsers, Spotify, Discord, or Zoom, which do not host a ToneMixer Audio Unit in their system output path. |

### Current implementation decision

Keep the public Core Audio tap for local Desktop and Per-App processing. Pin AVAudioEngine to the captured output device, mute the direct hardware path for the tap lifetime, and stop the wet engine before destroying the tap so teardown cannot briefly play dry and wet audio together. Do not blacklist communication apps. Treat digital recapture by another app as a separate streaming integration problem and do not claim that process-tap muting configures Discord or OBS.

To meet the stronger streaming requirement, a later opt-in design would need a virtual endpoint (or direct cooperation/plugin support from the capture client) and explicit user routing. Before adopting it, verify current Apple entitlement approval and App Store/TestFlight distribution requirements for the exact driver design. A desktop share and an app/window share must remain separate acceptance tests.

## References

- [Apple: Capturing system audio with Core Audio taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps)
- [Apple: CATapMuteBehavior](https://developer.apple.com/documentation/coreaudio/catapmutebehavior)
- [Apple: CATapDescription](https://developer.apple.com/documentation/coreaudio/catapdescription)
- [Apple: Capturing screen content in macOS](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos)
- [Apple: ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit)
- [Apple: Creating an audio device driver](https://developer.apple.com/documentation/audiodriverkit/creating-an-audio-device-driver)
- [Apple: AudioDriverKit](https://developer.apple.com/documentation/audiodriverkit)
- [Apple: Creating an Audio Server Driver Plug-in](https://developer.apple.com/documentation/coreaudio/creating-an-audio-server-driver-plug-in)
- [Apple: Building an Audio Server Plug-in and Driver Extension](https://developer.apple.com/documentation/coreaudio/building-an-audio-server-plug-in-and-driver-extension)
- [Rogue Amoeba: Loopback and screen recording setup](https://rogueamoeba.com/support/knowledgebase/?showArticle=Loopback-ScreenRecording)
- [BlackHole project](https://github.com/ExistentialAudio/BlackHole)
- [Apple Developer Forums: Process tap zero-buffer report on macOS 26 beta](https://developer.apple.com/forums/thread/825780)
