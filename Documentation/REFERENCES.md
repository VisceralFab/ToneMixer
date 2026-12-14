# References and applied skills

## Design references

- Vitality: user-provided screenshot, 14 December 2026. Used as visual reference only; exact matching repository could not be established from its name, and no Vitality source code was used.
- [SoundDial](https://apps.apple.com/it/app/sounddial-aumento-volume/id6772792641?mt=12): system/per-app mixer and quick access.
- [SoundFlow](https://apps.apple.com/us/app/soundflow-app-volume-mixer/id6799475093?mt=12): process detection and source organization.
- [Anytune](https://apps.apple.com/it/app/anytune-pratica-perfezionato/id722444976?mt=12): pitch/tempo control.
- [Music Speed Changer](https://apps.apple.com/it/app/music-speed-changer/id1595494271): intuitive independent controls.
- [432 Player](https://apps.apple.com/us/app/432-player-music-in-432-hz/id633600716): tuning shortcuts.

## Technical references

- [Apple: Core Audio taps](https://developer.apple.com/documentation/CoreAudio/capturing-system-audio-with-core-audio-taps), [CATapDescription](https://developer.apple.com/documentation/coreaudio/catapdescription), [AVAudioUnitTimePitch](https://developer.apple.com/documentation/avfaudio/avaudiounittimepitch), [AVAudioUnitEQ](https://developer.apple.com/documentation/avfaudio/avaudiouniteq).
- [Apple: MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra), [Liquid Glass WWDC25](https://developer.apple.com/videos/play/wwdc2025/323/), [WidgetKit linking](https://developer.apple.com/documentation/widgetkit/linking-to-specific-app-scenes-from-your-widget-or-live-activity), [App Sandbox](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox).
- [Tonepose](https://github.com/metezem/tonepose): native New Time Pitch Audio Unit and process-tap lifecycle; source inspected for technical feasibility, not vendored.
- [AudioCap](https://github.com/insidegui/AudioCap): capture setup, HAL property access, process discovery; source inspected to check API contracts, not vendored.
- [App-Audio-Controller](https://github.com/patiwwb/App-Audio-Controller): sandbox configuration precedent (developer report, not this project's validation).
- [PitchTap](https://github.com/gkudva96/pitchtap): alternative approach with external DSP; no GPL code is included.

## Scientific background

- [ISO 16:1975](https://www.iso.org/standard/3601.html): musical reference pitch; the 432 shortcut is mathematical rather than a health claim.
- [ISO 226:2023](https://www.iso.org/search.html?q=ISO%20226%3A2023): equal-loudness contours; does not define the preset settings.
- [FabFilter: Frequency range characteristics](https://www.fabfilter.com/learn/equalization/frequency-range-characteristics): vocabulary for timbral differences.
- [Calamassi & Pomponi 2019](https://pubmed.ncbi.nlm.nih.gov/31031095/): exploratory study; insufficient evidence for therapeutic labeling.

## Skills consulted

The uploaded `Skills.zip` was inspected directly. Applied the relevant `swiftui-pro`, `swift-concurrency-pro`, `macos-design-guidelines`, HIG control/menu/layout/system foundations and `apple-design` guidance, plus Impeccable's design/craft principles. Platform-irrelevant tvOS/watchOS/iPadOS/presentation/data-store skills were not applied to this Mac-only prototype. No existing product/design files were present; this project includes new PRODUCT and DESIGN files.

[apple-design-skill by dickwu](https://github.com/dickwu/apple-design-skill) was read using GitHub, specifically `SKILL.md`, `references/hig/designing-for-macos.md` (Best practices) and `references/hig/liquid-glass.md` (The two layers / Apple's rules / SwiftUI). The main principles adopted are native controls, glass reserved for the functional layer, adaptive semantic colors, a resizable main window and clear status/labels. This is not a completed visual compliance audit: the native interface cannot be rendered in the authoring environment, and no automated Impeccable launcher was run. No third-party SDK or skill runtime is shipped.
