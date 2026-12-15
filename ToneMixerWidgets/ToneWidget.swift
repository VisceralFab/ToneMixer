import SwiftUI
import WidgetKit

struct ToneWidgetEntry: TimelineEntry { let date: Date }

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
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Pitch & tuning", systemImage: "waveform")
                .font(.headline)
            HStack(spacing: 8) {
                action("−1 st", host: "down")
                action("+1 st", host: "up")
                action("440 Hz", host: "standard")
                action("432 Hz", host: "alternative")
            }
            .frame(maxHeight: .infinity)
        }
        .padding(4)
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
    private let profiles = ["original", "crisp", "warm", "light", "deep", "airy", "soft", "clear"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Mixer presets", systemImage: "slider.horizontal.3")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                ForEach(profiles, id: \.self) { profile in
                    Link(destination: URL(string: "tonemixer://profile?name=\(profile)")!) {
                        Text(profile.capitalized)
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
        StaticConfiguration(kind: "ToneMixerPitchWidget", provider: ToneWidgetProvider()) { _ in
            TonePitchWidgetView()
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
        .supportedFamilies([.systemSmall])
    }
}

@main
struct ToneMixerWidgets: WidgetBundle {
    var body: some Widget {
        TonePitchWidget()
        TonePresetWidget()
    }
}
