import SwiftUI
import UniformTypeIdentifiers

struct SourceSignal: View {
    var waveHeight: CGFloat = 52
    @Environment(MixerManager.self) private var mixer
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(mixer.statusText)
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle("Bypass effects", isOn: Binding(get: { mixer.bypass }, set: mixer.setBypass))
                    .toggleStyle(.switch).controlSize(.small).disabled(!mixer.isRunning)
                    .help("Compare with the original sound.")
            }
            SignalWave(running: mixer.isRunning, height: waveHeight) { mixer.waveform }
            if let message = mixer.message {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }
}

struct MixerPowerButton: View {
    @Environment(MixerManager.self) private var mixer

    var body: some View {
        Button(
            mixer.isStarting ? "Cancel connection" : mixer.isPowered ? "Turn Off" : "Turn On",
            systemImage: "power"
        ) {
            mixer.togglePlayback()
        }
        .accessibilityValue(mixer.isStarting ? "Connecting" : mixer.isPowered ? "On" : "Off")
        .help(mixer.isPowered ? "Turn off audio processing" : "Turn on audio processing")
        .disabled(!mixer.canStart && !mixer.isPowered)
    }
}

struct SignalWave: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let running: Bool
    let height: CGFloat
    let samplesProvider: () -> [Float]
    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.20 : 1.0 / 60, paused: !running)) { _ in
            let samples = running ? samplesProvider() : []
            Canvas { context, size in
                let center = size.height / 2
                let baseline = Path { path in
                    path.move(to: CGPoint(x: 0, y: center))
                    path.addLine(to: CGPoint(x: size.width, y: center))
                }
                context.stroke(baseline, with: .color(.secondary.opacity(0.20)), lineWidth: 1)
                guard samples.count > 1 else { return }
                let barCount = max(2, Int(size.width / 3))
                let step = size.width / CGFloat(barCount)
                var outer = Path()
                var inner = Path()
                for index in 0..<barCount {
                    let progress = (Double(index) + 0.5) / Double(barCount)
                    let offset = progress * Double(samples.count - 1)
                    let left = Int(offset)
                    let right = min(left + 1, samples.count - 1)
                    let fraction = Float(offset - Double(left))
                    let peak = samples[left] + (samples[right] - samples[left]) * fraction
                    let neighbor = (samples[max(0, left - 1)] + samples[min(samples.count - 1, right + 1)]) / 2
                    let level = max(0, peak * 0.65 + neighbor * 0.35)
                    guard level > 0.0005 else { continue }
                    let taper = pow(sin(.pi * progress), 0.65)
                    let x = (CGFloat(index) + 0.5) * step
                    let amplitude = CGFloat(pow(level, 0.35) * Float(taper)) * (center - 2)
                    outer.move(to: CGPoint(x: x, y: center - amplitude))
                    outer.addLine(to: CGPoint(x: x, y: center + amplitude))
                    inner.move(to: CGPoint(x: x, y: center - amplitude * 0.56))
                    inner.addLine(to: CGPoint(x: x, y: center + amplitude * 0.56))
                }
                let stroke = StrokeStyle(lineWidth: 1, lineCap: .round)
                context.stroke(outer, with: .color(.accentColor.opacity(0.35)), style: stroke)
                context.stroke(inner, with: .color(.accentColor.opacity(0.8)), style: stroke)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct LocalMixer: View {
    @Environment(MixerManager.self) private var mixer
    var compact = false
    var waveHeight: CGFloat = 88

    var body: some View {
        VStack(spacing: compact ? 10 : 20) {
            if compact {
                DeckView(deck: mixer.left, name: "A", compact: true)
                DeckView(deck: mixer.right, name: "B", compact: true)
            } else {
                HStack(spacing: 22) {
                    DeckView(deck: mixer.left, name: "A", waveHeight: waveHeight)
                        .id(ObjectIdentifier(mixer.left))
                    Divider()
                    DeckView(deck: mixer.right, name: "B", waveHeight: waveHeight)
                        .id(ObjectIdentifier(mixer.right))
                }
                .fixedSize(horizontal: false, vertical: true)
                Divider()
            }
            HStack(spacing: 12) {
                Button("Swap tracks", systemImage: "arrow.left.arrow.right") { mixer.swapDecks() }
                    .labelStyle(.iconOnly).help("Swap A and B without changing the mix")
                Text("A").font(.headline)
                NativeAudioSlider(
                    value: Binding(get: { mixer.fade }, set: { mixer.fade = Crossfader.snap($0) }),
                    range: 0...1, label: "Crossfader", tickCount: 5
                )
                .frame(height: 26)
                .help("Snaps at 25%, 50% and 75%")
                Text("B").font(.headline)
                Button("Center mix", systemImage: "equal.circle") { mixer.fade = 0.5 }
                    .labelStyle(.iconOnly).help("Center mix")
            }
            .disabled(mixer.left.url == nil || mixer.right.url == nil)
            if mixer.settings.pitch != 0 {
                Button("Reset master pitch (\(mixer.settings.pitch / 100, specifier: "%+.2f") st)") {
                    mixer.setPitch(0)
                }
            }
            if let message = mixer.message {
                Label(message, systemImage: "exclamationmark.triangle").font(.caption)
            }
        }
    }
}

private struct DeckView: View {
    @Environment(MixerManager.self) private var mixer
    @Bindable var deck: LocalDeck
    let name: String
    var compact = false
    var waveHeight: CGFloat = 88
    @State private var choosing = false
    @State private var editing = false
    private let notes = ["C","C♯","D","E♭","E","F","F♯","G","A♭","A","B♭","B"]

    private func title(_ key: Int) -> String {
        notes[key % 12] + (key >= 12 ? " minor" : " major")
    }

    private var tuning: String {
        guard let key = deck.key else { return "Key —" }
        let shift = mixer.bypass ? 0 : deck.effects(mixer.settings).pitch / 100
        let note = (key + 12 + Int(shift.rounded())) % 12
        let cents = Int(((shift - shift.rounded()) * 100).rounded())
        return title(note + key / 12 * 12) + (cents == 0 ? "" : String(format: " %+d¢", cents))
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: compact ? 8 : 12) {
                Text(name).font(.headline).foregroundStyle(Color.accentColor)
                Button(deck.playing ? "Pause" : "Play", systemImage: deck.playing ? "pause.fill" : "play.fill") {
                    mixer.toggle(deck)
                }
                .labelStyle(.iconOnly).disabled(deck.url == nil)
                Button { choosing = true } label: {
                    Text(deck.url?.deletingPathExtension().lastPathComponent ?? "Add Track…")
                        .font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if compact, let bpm = deck.bpm {
                    Text("\(bpm * (mixer.bypass ? 1 : deck.rate), specifier: "%.1f") BPM").font(.caption)
                }
                Button("Choose track \(name)", systemImage: "chevron.up.chevron.down") { choosing = true }
                    .labelStyle(.iconOnly).help("Choose track \(name)")
            }
            if !compact {
                TrackTimeline(deck: deck, height: waveHeight)
                HStack(spacing: 10) {
                    if let bpm = deck.bpm {
                        NumericControl(title: "Playback BPM", value: bpm * (mixer.bypass ? 1 : deck.rate),
                                       limits: (bpm * 0.5)...(bpm * 2), unit: "BPM") {
                            deck.rate = $0 / bpm
                        }.disabled(mixer.bypass)
                    } else {
                        Text(deck.analyzing ? "Analyzing…" : "BPM —").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button(tuning) { editing = true }
                        .buttonStyle(.borderless)
                        .disabled(deck.analyzing || deck.url == nil)
                        .help("Edit original BPM and key")
                        .popover(isPresented: $editing) { metadata }
                    Button("Restore track", systemImage: "arrow.counterclockwise") {
                        deck.reset()
                        deck.audio.apply(deck.effects(mixer.settings), local: true, bypass: mixer.bypass)
                    }.labelStyle(.iconOnly).disabled(deck.url == nil)
                }
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        Text("Tempo")
                        Slider(value: $deck.rate, in: MixSettings.tempoLimits) { Text("Tempo") }.labelsHidden()
                        Button("Match BPM") {
                            if let rate = matchingRate { deck.rate = rate }
                        }
                        .disabled(matchingRate == nil)
                        .help("Match this track to the other deck")
                    }
                    HStack(spacing: 12) {
                        Text("Pitch")
                        Spacer()
                        NumericControl(title: "Semitones", value: deck.shift, limits: -10...10, unit: "st") {
                            deck.shift = $0
                        }
                        Stepper("Pitch", value: $deck.shift, in: -10...10, step: 0.5).labelsHidden()
                    }
                    .onChange(of: deck.shift) {
                        deck.audio.apply(deck.effects(mixer.settings), local: true, bypass: mixer.bypass)
                    }
                }
                .disabled(deck.url == nil || mixer.bypass)
            }
        }
        .frame(maxWidth: .infinity)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.audio]) { result in
            do { mixer.load(try result.get(), into: deck) }
            catch { mixer.showError(error.localizedDescription) }
        }
    }

    private var matchingRate: Double? {
        let other = deck === mixer.left ? mixer.right : mixer.left
        return deck.matchingRate(to: other)
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Original track").font(.headline)
            TextField("BPM", value: Binding(get: { deck.bpm ?? 0 }, set: {
                if (1...400).contains($0) { deck.bpm = $0 }
            }), format: .number)
            Picker("Key", selection: $deck.key) {
                Text("Unknown").tag(nil as Int?)
                ForEach(0..<24, id: \.self) { i in Text(title(i)).tag(Optional(i)) }
            }
            Button("Done") { editing = false }.keyboardShortcut(.defaultAction)
        }.padding().frame(width: 230)
    }
}

private struct TrackTimeline: View {
    let deck: LocalDeck
    let height: CGFloat
    @GestureState private var preview: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let track = deck.overview {
            VStack(spacing: 6) {
                GeometryReader { proxy in
                    let width = max(1, proxy.size.width)
                    ZStack(alignment: .leading) {
                        WaveBars(peaks: track.peaks)
                        TimelineView(.animation(minimumInterval: reduceMotion ? 0.2 : 1 / 30,
                                                paused: !deck.playing)) { _ in
                            let time = preview ?? deck.position
                            let x = width * min(1, max(0, time / track.duration))
                            ZStack(alignment: .leading) {
                                Rectangle().fill(.tint.opacity(0.13)).frame(width: x)
                                Rectangle().fill(.primary).frame(width: 2).offset(x: max(0, x - 1))
                            }
                            .overlay(alignment: .bottomLeading) {
                                Text(clock(time)).offset(y: 20)
                            }
                        }
                    }
                    .frame(width: width, height: height, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .updating($preview) { drag, state, _ in
                            state = track.duration * min(1, max(0, drag.location.x / width))
                        }
                        .onEnded { drag in deck.seek(track.duration * drag.location.x / width) })
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Playback position")
                    .accessibilityValue(clock(deck.position))
                    .accessibilityAdjustableAction { direction in
                        deck.seek(deck.position + (direction == .increment ? 5 : -5))
                    }
                }
                .frame(height: height)
                Text(clock(track.duration)).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        } else {
            ZStack {
                Divider()
                if deck.url != nil { Text(deck.loadingWave ? "Reading waveform…" : "Waveform unavailable").font(.caption).padding(6).background(.regularMaterial) }
            }
            .frame(height: height + 20)
        }
    }

    private func clock(_ seconds: Double) -> String {
        let time = Int(max(0, seconds))
        return String(format: "%d:%02d", time / 60, time % 60)
    }
}

private struct WaveBars: View {
    let peaks: [Float]

    var body: some View {
        Canvas { context, size in
            let count = max(1, min(peaks.count, Int(size.width / 2.5)))
            let step = size.width / CGFloat(count)
            var path = Path()
            for bar in 0..<count {
                let range = (bar * peaks.count / count)..<((bar + 1) * peaks.count / count)
                let level = min(1, CGFloat(peaks[range].max() ?? 0))
                let half = max(0.75, sqrt(level) * size.height * 0.48)
                let x = (CGFloat(bar) + 0.5) * step
                path.move(to: CGPoint(x: x, y: size.height / 2 - half))
                path.addLine(to: CGPoint(x: x, y: size.height / 2 + half))
            }
            context.stroke(path, with: .color(.accentColor), lineWidth: 1.5)
        }
    }
}
