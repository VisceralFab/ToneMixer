import AppKit
import CoreAudio
import Darwin

@MainActor
enum SourceDiscovery {
    static func scan(keeping selectedID: String? = nil) throws -> [AudioSource] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownBundle = Bundle.main.bundleIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.processIdentifier != ownPID && !$0.isTerminated && $0.bundleURL?.pathExtension == "app"
                && $0.activationPolicy != .prohibited
                && !utilityApps.contains($0.bundleIdentifier ?? "")
        }
        let byResourceGroup = Dictionary(grouping: apps) { resourceGroup(of: $0.processIdentifier) }
        var grouped: [String: AudioSource] = [:]
        for app in apps {
            let source = entry(for: app)
            grouped[source.id] = source
        }
        for object in try HALProperties.processList() {
            guard let pid = try? HALProperties.read(object, kAudioProcessPropertyPID, initial: pid_t(-1)), pid > 0, pid != ownPID else { continue }
            let bundle = (try? HALProperties.string(object, kAudioProcessPropertyBundleID)) ?? ""
            if bundle == ownBundle { continue }
            let exact = apps.first { $0.processIdentifier == pid }
            // Chromium-style helpers inherit their app's bundle prefix.
            let parent = apps.filter { app in
                guard app.activationPolicy == .regular else { return false }
                guard let id = app.bundleIdentifier else { return false }
                return bundle == id || bundle.hasPrefix(id + ".")
            }.max { ($0.bundleIdentifier?.count ?? 0) < ($1.bundleIdentifier?.count ?? 0) }
            // Safari's WebKit XPC services share its resource group instead of its bundle prefix.
            // A WebKit process belonging to another app must stay out of Safari's tap.
            let app: NSRunningApplication
            if let direct = parent ?? exact {
                app = direct
            } else if bundle.hasPrefix("com.apple.WebKit.") {
                let group = resourceGroup(of: pid)
                guard group != 0, let matches = byResourceGroup[group], matches.count == 1,
                      let owner = matches.first else { continue }
                app = owner
            } else { continue }
            let entry = entry(for: app)
            let running = (try? HALProperties.read(object, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0))) == 1
            var source = grouped[entry.id] ?? entry
            source.processIDs.append(object)
            source.active = source.active || running
            grouped[entry.id] = source
        }
        return grouped.values.filter { source in
            source.active || source.id == selectedID || mediaApps.contains(source.id) || hasMediaCategory(source)
        }.map { source in
            var copy = source; copy.processIDs.sort(); return copy
        }.sorted {
            if $0.active != $1.active { return $0.active }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private static func resourceGroup(of pid: pid_t) -> UInt64 {
        // XNU's PROC_PIDCOALITIONINFO flavour reports resource, jetsam, and three reserved IDs.
        // An unavailable or differently sized result must not attribute another app's audio.
        let coalitionInfo: Int32 = 20
        var ids = [UInt64](repeating: 0, count: 5)
        let size = Int32(ids.count * MemoryLayout<UInt64>.stride)
        guard proc_pidinfo(pid, coalitionInfo, 0, &ids, size) == size, ids[0] > 1 else { return 0 }
        return ids[0]
    }

    private static let utilityApps: Set<String> = [
        "com.apple.finder", "com.apple.iCal", "com.apple.AddressBook", "com.apple.Notes",
        "com.apple.reminders", "com.apple.systempreferences", "com.apple.Terminal",
        "com.apple.ActivityMonitor", "com.apple.TextEdit", "com.apple.Preview",
        "com.apple.calculator", "com.apple.dt.Xcode", "com.apple.Safari.SandboxBroker"
    ]

    private static let mediaApps: Set<String> = [
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome",
        "org.mozilla.firefox", "com.microsoft.edgemac", "com.brave.Browser",
        "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "company.thebrowser.Browser",
        "app.zen-browser.zen", "com.apple.Music", "com.apple.podcasts", "com.apple.TV",
        "com.apple.QuickTimePlayerX", "com.spotify.client", "org.videolan.vlc",
        "com.colliderli.iina", "com.hnc.Discord", "us.zoom.xos", "com.valvesoftware.steam"
    ]

    private static func hasMediaCategory(_ source: AudioSource) -> Bool {
        guard let path = source.bundlePath, let category = Bundle(path: path)?
            .object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String else { return false }
        let suffix = category.split(separator: ".").last ?? ""
        return ["music", "video", "entertainment", "games"].contains(suffix) || suffix.hasSuffix("-games")
    }

    private static func entry(for app: NSRunningApplication) -> AudioSource {
        AudioSource(
            id: app.bundleIdentifier ?? app.bundleURL?.path ?? "app.\(app.processIdentifier)",
            name: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "Application",
            bundlePath: app.bundleURL?.path,
            processIDs: [],
            active: false
        )
    }
}
