import AppKit
import Carbon.HIToolbox
import os.log

private let log = Logger(subsystem: "com.itsytv.app", category: "Hotkey")

final class HotkeyManager {
    static let shared = HotkeyManager()

    /// Modifier-only key codes (Cmd, Shift, Caps Lock, Option, Ctrl, Fn).
    private static let modifierKeyCodes: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    private var hotkeys: [UInt32: (id: EventHotKeyID, ref: EventHotKeyRef?, deviceID: String)] = [:]
    private var nextId: UInt32 = 1
    var onHotkeyPressed: ((String) -> Void)?

    private init() {
        installCarbonHandler()
    }

    /// Validates a key-down event for global hotkey recording.
    /// Uses `ShortcutKeys.relevantModifiers` (⌘⌥⌃⇧) so Caps Lock, Fn, or arrow
    /// numeric-pad flags alone cannot register bare global hotkeys.
    static func recordedGlobalHotkey(
        modifiers rawModifiers: NSEvent.ModifierFlags,
        keyCode: UInt16
    ) -> ShortcutKeys? {
        let modifiers = rawModifiers.intersection(ShortcutKeys.relevantModifiers)
        guard !modifiers.isEmpty else { return nil }
        guard !modifierKeyCodes.contains(keyCode) else { return nil }
        return ShortcutKeys(modifiers: modifiers.rawValue, keyCode: keyCode)
    }

    private func installCarbonHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, _) -> OSStatus in
                var hotkeyID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotkeyID
                )
                HotkeyManager.shared.handleHotkey(id: hotkeyID.id)
                return noErr
            },
            1,
            &eventType,
            nil,
            nil
        )
    }

    private func handleHotkey(id: UInt32) {
        guard let entry = hotkeys[id] else { return }
        DispatchQueue.main.async {
            self.onHotkeyPressed?(entry.deviceID)
        }
    }

    @discardableResult
    func register(deviceID: String, keys: ShortcutKeys) -> Bool {
        unregister(deviceID: deviceID)

        let modifiers = carbonModifiers(from: NSEvent.ModifierFlags(rawValue: keys.modifiers))
        guard modifiers != 0 else {
            log.error("Refusing to register global hotkey without modifiers for device \(deviceID)")
            return false
        }

        let id = nextId
        nextId += 1

        let hotkeyID = EventHotKeyID(signature: OSType(0x4954_5359), id: id) // "ITSY"
        var hotkeyRef: EventHotKeyRef?

        let status = RegisterEventHotKey(
            UInt32(keys.keyCode),
            modifiers,
            hotkeyID,
            GetApplicationEventTarget(),
            0,
            &hotkeyRef
        )

        if status == noErr {
            hotkeys[id] = (hotkeyID, hotkeyRef, deviceID)
            return true
        } else {
            log.error("RegisterEventHotKey failed (status \(status)) for device \(deviceID)")
            return false
        }
    }

    func unregister(deviceID: String) {
        for (id, entry) in hotkeys where entry.deviceID == deviceID {
            if let ref = entry.ref {
                UnregisterEventHotKey(ref)
            }
            hotkeys.removeValue(forKey: id)
        }
    }

    func unregisterAll() {
        for entry in hotkeys.values {
            if let ref = entry.ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotkeys.removeAll()
        nextId = 1
    }

    func reregisterAll() {
        unregisterAll()

        // Re-register from storage
        for (deviceID, keys) in HotkeyStorage.loadAll() {
            register(deviceID: deviceID, keys: keys)
        }
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        return modifiers
    }
}

enum HotkeyStorage {
    private static let storageKey = "deviceHotkeys"

    @discardableResult
    static func save(
        deviceID: String,
        keys: ShortcutKeys?,
        defaults: UserDefaults = .standard,
        register: (String, ShortcutKeys) -> Bool = { HotkeyManager.shared.register(deviceID: $0, keys: $1) },
        unregister: (String) -> Void = { HotkeyManager.shared.unregister(deviceID: $0) }
    ) -> Bool {
        var all = loadAll(defaults: defaults)
        let previousKeys = all[deviceID]

        if let keys {
            guard register(deviceID, keys) else {
                if let previousKeys {
                    _ = register(deviceID, previousKeys)
                }
                return false
            }
            all[deviceID] = keys
        } else {
            unregister(deviceID)
            all.removeValue(forKey: deviceID)
        }

        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: storageKey)
        }
        return true
    }

    static func load(deviceID: String, defaults: UserDefaults = .standard) -> ShortcutKeys? {
        loadAll(defaults: defaults)[deviceID]
    }

    static func loadAll(defaults: UserDefaults = .standard) -> [String: ShortcutKeys] {
        guard let data = defaults.data(forKey: storageKey),
              let all = try? JSONDecoder().decode([String: ShortcutKeys].self, from: data) else {
            return [:]
        }
        return all
    }
}
