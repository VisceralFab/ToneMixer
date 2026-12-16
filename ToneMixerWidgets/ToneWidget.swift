import SwiftUI
import WidgetKit

struct ToneWidgetEntry: TimelineEntry {
    let date: Date
    let cents = UserDefaults(suiteName: "8U8G9Z52A7.com.visceral.tm.shared")?.double(forKey: "pitch") ?? 0
}

struct ToneWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ToneWidgetEntry { .init(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (ToneWidgetEntry) -> Void) {
        completion(.init(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ToneWidgetEntry>) -> Void) {
        completion(Timeline(entries: [.init(date: .now)], policy: .never))
    }
}

/// A compact quick-tuning widget; each action opens ToneMixer and updates its shared settings.
struct TonePitchWidgetView: View {
    let entry: ToneWidgetEntry

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.cents / 100, format: .number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))
                    .font(.title2.bold())
                Text("st")
                Spacer()
                Text(440 * pow(2, entry.cents / 1200), format: .number.precision(.fractionLength(2)))
                    .font(.title2.bold())
                Text("Hz")
            }
            .monospacedDigit()
            HStack(spacing: 6) {
                action("−1", host: "down")
                action("−0.5", host: "down50")
                Link(destination: URL(string: "tonemixer://standard")!) {
                    Image(systemName: "arrow.counterclockwise")
                        .accessibilityLabel("Restore original pitch")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 9))
                }
                action("+0.5", host: "up50")
                action("+1", host: "up")
            }
            HStack {
                action("440 Hz", host: "standard")
                action("432 Hz", host: "alternative")
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func action(_ title: String, host: String) -> some View {
        Link(destination: URL(string: "tonemixer://\(host)")!) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
        }
    }
}

/// This widget only selects a mixer profile; editing and saving profiles stays in the app.
struct TonePresetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    private var profiles: [String] {
        let quick = ["original", "bass", "vocals", "full", "instruments", "soft"]
        return family == .systemSmall ? quick : quick + ["crisp", "warm", "light", "deep", "airy", "clear"]
    }
    private let names = ["bass": "Bass Boost", "vocals": "Vocals", "full": "Full Sound", "instruments": "Instruments"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Mixer presets", systemImage: "slider.horizontal.3")
                .font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: family == .systemSmall ? 2 : 4), spacing: 5) {
                ForEach(profiles, id: \.self) { profile in
                    Link(destination: URL(string: "tonemixer://profile?name=\(profile)")!) {
                        Text(names[profile] ?? profile.capitalized)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 25)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            }
        }
        .padding(3)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct TonePitchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ToneMixerPitchWidget", provider: ToneWidgetProvider()) { entry in
            TonePitchWidgetView(entry: entry)
        }
        .configurationDisplayName("Pitch & Tuning")
        .description("Adjust pitch or switch reference tuning.")
        .supportedFamilies([.systemMedium])
    }
}

struct TonePresetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ToneMixerPresetWidget", provider: ToneWidgetProvider()) { _ in
            TonePresetWidgetView()
        }
        .configurationDisplayName("Mixer Presets")
        .description("Choose a sound profile. Edit and save profiles in ToneMixer.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct ToneMixerWidgets: WidgetBundle {
    var body: some Widget {
        TonePitchWidget()
        TonePresetWidget()
    }
}
