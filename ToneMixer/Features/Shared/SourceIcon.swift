import SwiftUI
import AppKit

struct SourceIcon: View {
    let source: AudioSource
    var body: some View {
        Group {
            if let path = source.bundlePath {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: source.isDesktop ? "desktopcomputer" : source.isLocal ? "music.note" : "waveform")
                    .font(.system(size: 17, weight: .medium))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}
