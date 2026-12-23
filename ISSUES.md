# Known issues

All 12 findings from the 2026-07-02 codebase review have been resolved:

- **SettingsView** — Launch at login, live paired-device refresh, device name lookup, and hotkey cleanup on unpair are implemented.
- **Panel keyboard monitor** — Scoped to the remote panel window so keys are not hijacked from other windows.
- **pendingOpenDeviceID** — Expires on timeout and clears appropriately instead of persisting indefinitely.
- **Hotkey registration failure** — Registration errors are logged and surfaced instead of silently persisting broken shortcuts.
- **Stale unpair-hint timers** — Replaced `DispatchQueue.main.asyncAfter` with a cancellable SwiftUI `.task(id: manager.connectionStatus)`.
- **pendingSeekTarget freeze** — Cleared on server catch-up, 5-second timeout, or track change; replaced idle Combine timer with a `.task` loop active only while playing/seeking and visible.
- **Debug logging** — Demoted leftover `.error` / `.public` debug traces.
- **0.3 s polling timer** — Replaced with event-driven observation.
- **RemoteButtonGestureNSView.mouseUp** — Cancels clicks when dragged outside button bounds and invalidates hold timers on removal/deinit.
- **hasPairedDevice staleness** — Computed directly from `KeychainStorage`.
- **Empty deviceID fallback** — Guarded against persisting hotkeys under an empty device ID.
- **Escape during pairing** — Cancels PIN pairing cleanly.

## Observations (not defects)

- `syncActivationBehavior` uses the private `_setPreventsActivation:` selector — fenced out of the App Store build and documented with FB16484811.
- The stopgap tvOS 26.5 apps gate has been removed, and unit tests now live under `itsytvTests/`.
