# Design direction — ToneMixer

## Visual language

ToneMixer uses native controls and lightly tinted groups. The main window places pitch beside reference tuning and gives the equalizer the full width. The menu-bar panel stacks the same controls vertically and links to the full window for the ten faders.

- **Background:** semantic window background and lightly tinted groups. Light and dark appearance follow the OS.
- **Accent:** restrained adaptive blue, sRGB (0.078, 0.420, 0.820) in light, (0.320, 0.660, 0.990) in dark. Mainly pitch, selection, signal and primary action.
- **Typography:** SF system type; rounded, monospaced digits for pitch values; secondary label style for explanations. No bundled fonts.
- **Liquid Glass:** native menu-bar window, toolbar, system controls, and the primary action using Apple's glass button style on macOS 26+. Older macOS versions get native bordered controls. Glass belongs to the functional layer, not the content cards. No custom blur approximation.
- **Accessibility:** semantic labels, selected checkmarks independent of color, native focus and keyboard shortcuts, no decorative animation; OS appearance and accessibility settings are respected by system materials. Actual VoiceOver/contrast and Reduce Transparency need Mac testing.
- **Source picker:** a popover with Desktop, media apps, browsers, games, other apps producing sound, and Import Audio. Switching live sources releases the previous capture before connecting to the next one. The waveform interpolates recent signal peaks from the selected processing graph.
- **Pitch:** −10 to +10 semitones. Optional guides snap the slider to half semitones. Fine adjustments and the separate Reference Tuning panel keep exact values. The equivalent A4 readout assumes a 440 Hz source.
- **Profiles:** ten editable frequency bands from 31.5 Hz to 16 kHz, ±12 dB per band, and intensity. Save Profile captures those EQ settings under a name. Each source also remembers its last pitch and EQ settings.
- **Widget:** clear actions rather than a miniature mixer or fake real-time values. It opens the host app for changes.

## Reference mapping

| Reference | Adopted design pattern |
|---|---|
| Vitality (user-provided screenshot) | Native menu-bar popover, vertical scroll, grouped sections, visible numerical values |
| SoundDial | Source-based system mixer, compact audio controls |
| SoundFlow | Automatically discovered audio process list |
| Anytune | Direct pitch control independent from tempo |
| Music Speed Changer | Straightforward numeric feedback and independent controls |
| 432 Player | One-tap reference-tuning choices |

See `Documentation/REFERENCES.md` for links and technical references.
