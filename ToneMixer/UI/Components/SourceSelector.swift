import SwiftUI
import UniformTypeIdentifiers

struct SourceSelector: View {
    @Environment(MixerManager.self) private var mixer
    var compact = false
    @State private var importing = false
    @State private var choosing = false

    var body: some View {
        HStack(spacing: 10) {
            SourceIcon(source: mixer.selectedSource ?? (mixer.isLocal ? .local : .desktop))
            VStack(alignment: .leading, spacing: 3) {
                Text(mixer.selectedName).font(.body.weight(.medium)).lineLimit(1)
                if !compact {
                    Text(sourceDetail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button("Choose Source", systemImage: "chevron.up.chevron.down") {
                if !choosing { mixer.refresh() }
                choosing.toggle()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .help("Choose audio source")
            .disabled(mixer.isStarting)
            .popover(isPresented: $choosing, arrowEdge: .bottom) {
                sourcePicker
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls): if let url = urls.first { mixer.chooseFile(url) }
            case .failure(let error): mixer.showError(error.localizedDescription)
            }
        }
    }

    private var sourceDetail: String {
        if mixer.isDesktop { return "All compatible system audio" }
        if mixer.isLocal { return mixer.localURL?.lastPathComponent ?? "Choose an audio file" }
        return "Audio from this app"
    }

    private var sourcePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            choice(.desktop, detail: "System audio")
            if mixer.localURL != nil { choice(.local, detail: mixer.localURL?.lastPathComponent) }
            Divider()
            Text("Running Applications").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if let error = mixer.discoveryError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.secondary)
            } else if mixer.sources.isEmpty {
                Text("No running applications found.").font(.caption).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(mixer.sources) { source in
                            choice(source, detail: source.active ? "Playing audio" : nil)
                        }
                    }
                }
                .frame(maxHeight: 240)
            }
            Divider()
            Button("Import Audio…", systemImage: "folder") {
                choosing = false
                importing = true
            }
        }
        .padding(12)
        .frame(width: 290)
    }

    private func choice(_ source: AudioSource, detail: String?) -> some View {
        let selected = mixer.selectedID == source.id
        return Button {
            mixer.select(source)
            choosing = false
        } label: {
            HStack(spacing: 8) {
                SourceIcon(source: source)
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.name).lineLimit(1)
                    if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 4)
                if selected {
                    Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .padding(5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
