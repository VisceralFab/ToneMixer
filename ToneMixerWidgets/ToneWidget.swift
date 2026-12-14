import SwiftUI
import WidgetKit

struct ToneWidgetEntry: TimelineEntry { let date: Date }
struct ToneWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ToneWidgetEntry { .init(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (ToneWidgetEntry) -> Void) { completion(.init(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ToneWidgetEntry>) -> Void) {
        completion(Timeline(entries: [.init(date: .now)], policy: .never))
    }
}

/// Small = opens mixer. Medium = quick links that open the app and apply a pitch action.
/// No simulated live state and no shared group entitlement is required for these links.
struct ToneWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ToneWidgetEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("ToneMixer", systemImage: "waveform.circle.fill").font(.headline)
                Spacer(minLength: 0)
            }
            if family == .systemMedium {
                Text("Reference tuning").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    link("440 Hz", host: "standard")
                    link("432 Hz", host: "alternative")
                    link("−1 st", host: "down")
                    link("+1 st", host: "up")
                }
                HStack {
                    Text("Opens the mixer").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Link(destination: URL(string: "tonemixer://stop")!) { Label("Stop", systemImage: "stop.circle").font(.caption) }
                }
            } else {
                Spacer(minLength: 4)
                Image(systemName: "waveform").font(.system(size: 30, weight: .light)).foregroundStyle(.secondary)
                Text("Open mixer").font(.subheadline.weight(.medium))
                Text("Pitch & profiles").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "tonemixer://open")!)
    }
    private func link(_ title: String, host: String) -> some View {
        Link(destination: URL(string: "tonemixer://\(host)")!) {
            Text(title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 29)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

@main
struct ToneWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ToneMixerQuickControls", provider: ToneWidgetProvider()) { entry in
            ToneWidgetView(entry: entry)
        }
        .configurationDisplayName("ToneMixer")
        .description("Open the mixer or apply a quick tuning adjustment.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
