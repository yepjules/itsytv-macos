import XCTest
import Carbon.HIToolbox

final class HotkeyStorageTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "HotkeyStorageTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func keys(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags) -> ShortcutKeys {
        ShortcutKeys(modifiers: modifiers.rawValue, keyCode: UInt16(keyCode))
    }

    // MARK: - HotkeyStorage.save

    func testSavePersistsWhenRegistrationSucceeds() {
        let shortcut = keys(kVK_ANSI_1, [.command, .option])
        var registered: [(String, ShortcutKeys)] = []

        let saved = HotkeyStorage.save(
            deviceID: "tv-1",
            keys: shortcut,
            defaults: defaults,
            register: { id, k in
                registered.append((id, k))
                return true
            },
            unregister: { _ in XCTFail("Should not unregister on save") }
        )

        XCTAssertTrue(saved)
        XCTAssertEqual(registered.count, 1)
        XCTAssertEqual(registered.first?.0, "tv-1")
        XCTAssertEqual(registered.first?.1, shortcut)
        XCTAssertEqual(HotkeyStorage.load(deviceID: "tv-1", defaults: defaults), shortcut)
    }

    func testSaveDoesNotPersistWhenRegistrationFails() {
        let shortcut = keys(kVK_ANSI_1, [.command, .option])

        let saved = HotkeyStorage.save(
            deviceID: "tv-1",
            keys: shortcut,
            defaults: defaults,
            register: { _, _ in false },
            unregister: { _ in }
        )

        XCTAssertFalse(saved)
        XCTAssertNil(HotkeyStorage.load(deviceID: "tv-1", defaults: defaults))
    }

    func testSaveRollsBackPreviousHotkeyWhenRegistrationFails() {
        let original = keys(kVK_ANSI_1, [.command, .option])
        let conflicting = keys(kVK_ANSI_2, [.command, .option])

        XCTAssertTrue(HotkeyStorage.save(
            deviceID: "tv-1",
            keys: original,
            defaults: defaults,
            register: { _, _ in true },
            unregister: { _ in }
        ))

        var attempts: [ShortcutKeys] = []
        let saved = HotkeyStorage.save(
            deviceID: "tv-1",
            keys: conflicting,
            defaults: defaults,
            register: { _, k in
                attempts.append(k)
                return k == original
            },
            unregister: { _ in }
        )

        XCTAssertFalse(saved)
        XCTAssertEqual(attempts, [conflicting, original])
        XCTAssertEqual(HotkeyStorage.load(deviceID: "tv-1", defaults: defaults), original)
    }

    func testSaveNilRemovesHotkeyAndUnregisters() {
        let shortcut = keys(kVK_ANSI_1, [.command, .option])
        XCTAssertTrue(HotkeyStorage.save(
            deviceID: "tv-1",
            keys: shortcut,
            defaults: defaults,
            register: { _, _ in true },
            unregister: { _ in }
        ))

        var unregisteredIDs: [String] = []
        let removed = HotkeyStorage.save(
            deviceID: "tv-1",
            keys: nil,
            defaults: defaults,
            register: { _, _ in
                XCTFail("Should not register when clearing hotkey")
                return false
            },
            unregister: { unregisteredIDs.append($0) }
        )

        XCTAssertTrue(removed)
        XCTAssertEqual(unregisteredIDs, ["tv-1"])
        XCTAssertNil(HotkeyStorage.load(deviceID: "tv-1", defaults: defaults))
    }

    // MARK: - Modifier filtering

    func testRecorderRejectsBareKeysAndNonShortcutModifiers() {
        XCTAssertNil(HotkeyManager.recordedGlobalHotkey(modifiers: [], keyCode: UInt16(kVK_ANSI_A)))
        XCTAssertNil(HotkeyManager.recordedGlobalHotkey(modifiers: [.capsLock], keyCode: UInt16(kVK_ANSI_A)))
        XCTAssertNil(HotkeyManager.recordedGlobalHotkey(modifiers: [.function], keyCode: UInt16(kVK_F5)))
        XCTAssertNil(HotkeyManager.recordedGlobalHotkey(modifiers: [.numericPad, .function], keyCode: UInt16(kVK_UpArrow)))
        XCTAssertNil(HotkeyManager.recordedGlobalHotkey(modifiers: [.capsLock, .function, .numericPad], keyCode: UInt16(kVK_RightArrow)))
    }

    func testRecorderRejectsModifierOnlyKeyCodes() {
        for modifierKeyCode: UInt16 in 54...63 {
            XCTAssertNil(
                HotkeyManager.recordedGlobalHotkey(modifiers: [.command], keyCode: modifierKeyCode),
                "Modifier keyCode \(modifierKeyCode) should be ignored"
            )
        }
    }

    func testRecorderStripsIrrelevantModifiersAndAcceptsValidShortcut() {
        let recorded = HotkeyManager.recordedGlobalHotkey(
            modifiers: [.command, .capsLock, .function, .numericPad],
            keyCode: UInt16(kVK_UpArrow)
        )
        XCTAssertEqual(recorded, keys(kVK_UpArrow, [.command]))

        let combo = HotkeyManager.recordedGlobalHotkey(
            modifiers: [.control, .option],
            keyCode: UInt16(kVK_Space)
        )
        XCTAssertEqual(combo, keys(kVK_Space, [.control, .option]))
    }
}
