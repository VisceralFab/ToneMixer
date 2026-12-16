import Foundation
import CoreAudio

/// Stable bundle-based identity for preferences; process IDs are resolved again at start.
struct AudioSource: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var bundlePath: String?
    var processIDs: [AudioObjectID]
    var active: Bool
    static let desktop = AudioSource(id: "desktop", name: "Desktop", processIDs: [], active: true)
    static let local = AudioSource(id: "local", name: "Local Files", processIDs: [], active: false)
    var isDesktop: Bool { id == Self.desktop.id }
    var isLocal: Bool { id == Self.local.id }
}
