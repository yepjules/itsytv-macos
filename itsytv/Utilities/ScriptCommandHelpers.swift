import Foundation

/// Pure button names accepted by AppleScript `press button`, independent of `ItsytvCore`
/// so they can be unit-tested directly inside `itsytvTests`.
enum ScriptButton: String, Equatable, CaseIterable {
    case up, down, left, right, select, menu, home
    case volumeUp, volumeDown, siri, screensaver, sleep, wake
    case playPause, channelUp, channelDown, guide, pageUp, pageDown
}

enum ScriptCommandHelpers {
    static func companionButton(named raw: String) -> ScriptButton? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "up": return .up
        case "down": return .down
        case "left": return .left
        case "right": return .right
        case "select", "ok", "enter": return .select
        case "menu", "back": return .menu
        case "home", "tv": return .home
        case "volumeup", "volume_up", "volume-up", "volup": return .volumeUp
        case "volumedown", "volume_down", "volume-down", "voldown": return .volumeDown
        case "siri": return .siri
        case "screensaver": return .screensaver
        case "sleep": return .sleep
        case "wake": return .wake
        case "playpause", "play_pause", "play-pause", "toggle": return .playPause
        case "channelup", "channel_up", "channel-up": return .channelUp
        case "channeldown", "channel_down", "channel-down": return .channelDown
        case "guide": return .guide
        case "pageup", "page_up", "page-up": return .pageUp
        case "pagedown", "page_down", "page-down": return .pageDown
        default: return nil
        }
    }

    static func matchDevice<Device>(
        _ query: String,
        in devices: [Device],
        id: (Device) -> String,
        name: (Device) -> String
    ) -> Device? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()
        return devices.first {
            id($0).lowercased() == lowered || name($0).lowercased() == lowered
        }
    }

    static func resolveAppBundleID<App>(
        _ query: String,
        in apps: [App],
        bundleID: (App) -> String,
        name: (App) -> String
    ) -> String? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()
        return apps.first {
            bundleID($0).lowercased() == lowered || name($0).lowercased() == lowered
        }.map(bundleID) ?? trimmed
    }

    static func validatedLink(from raw: String?) -> URL? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              let url = URL(string: text),
              let scheme = url.scheme,
              !scheme.isEmpty else {
            return nil
        }
        return url
    }
}
