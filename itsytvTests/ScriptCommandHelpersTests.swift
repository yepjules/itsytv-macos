import XCTest

final class ScriptCommandHelpersTests: XCTestCase {
    private struct StubDevice: Equatable {
        let id: String
        let name: String
    }

    private struct StubApp {
        let bundleID: String
        let name: String
    }

    // MARK: - companionButton(named:)

    func testCompanionButtonParsesCanonicalNamesAndAliases() {
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "up"), .up)
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "  DOWN \n"), .down)
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "left"), .left)
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "right"), .right)

        for alias in ["select", "ok", "ENTER"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .select)
        }
        for alias in ["menu", "back"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .menu)
        }
        for alias in ["home", "TV"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .home)
        }
        for alias in ["volumeup", "volume_up", "volume-up", "volup"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .volumeUp)
        }
        for alias in ["volumedown", "volume_down", "volume-down", "voldown"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .volumeDown)
        }
        for alias in ["playpause", "play_pause", "play-pause", "toggle"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .playPause)
        }
        for alias in ["channelup", "channel_up", "channel-up"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .channelUp)
        }
        for alias in ["channeldown", "channel_down", "channel-down"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .channelDown)
        }
        for alias in ["pageup", "page_up", "page-up"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .pageUp)
        }
        for alias in ["pagedown", "page_down", "page-down"] {
            XCTAssertEqual(ScriptCommandHelpers.companionButton(named: alias), .pageDown)
        }

        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "siri"), .siri)
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "screensaver"), .screensaver)
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "sleep"), .sleep)
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "wake"), .wake)
        XCTAssertEqual(ScriptCommandHelpers.companionButton(named: "guide"), .guide)
    }

    func testCompanionButtonRejectsUnknownOrEmptyInput() {
        XCTAssertNil(ScriptCommandHelpers.companionButton(named: ""))
        XCTAssertNil(ScriptCommandHelpers.companionButton(named: "   "))
        XCTAssertNil(ScriptCommandHelpers.companionButton(named: "mute"))
        XCTAssertNil(ScriptCommandHelpers.companionButton(named: "foobar"))
    }

    // MARK: - Device matching

    func testMatchDeviceMatchesByIDOrNameCaseInsensitively() {
        let devices = [
            StubDevice(id: "ATV-Living-1", name: "Living Room"),
            StubDevice(id: "ATV-Office-2", name: "Office TV"),
        ]

        XCTAssertEqual(
            ScriptCommandHelpers.matchDevice("atv-office-2", in: devices, id: \.id, name: \.name),
            devices[1]
        )
        XCTAssertEqual(
            ScriptCommandHelpers.matchDevice("  living room  ", in: devices, id: \.id, name: \.name),
            devices[0]
        )
    }

    func testMatchDeviceReturnsNilWhenNoDeviceMatchesOrQueryEmpty() {
        let devices = [
            StubDevice(id: "ATV-Living-1", name: "Living Room"),
        ]

        XCTAssertNil(ScriptCommandHelpers.matchDevice("Bedroom TV", in: devices, id: \.id, name: \.name))
        XCTAssertNil(ScriptCommandHelpers.matchDevice("", in: devices, id: \.id, name: \.name))
        XCTAssertNil(ScriptCommandHelpers.matchDevice("   \n", in: devices, id: \.id, name: \.name))
    }

    // MARK: - App resolution

    func testResolveAppBundleIDMatchesNameOrBundleIDAndFallsBackToRaw() {
        let apps = [
            StubApp(bundleID: "com.google.ios.youtube", name: "YouTube"),
            StubApp(bundleID: "com.netflix.Netflix", name: "Netflix"),
        ]

        XCTAssertEqual(
            ScriptCommandHelpers.resolveAppBundleID("youtube", in: apps, bundleID: \.bundleID, name: \.name),
            "com.google.ios.youtube"
        )
        XCTAssertEqual(
            ScriptCommandHelpers.resolveAppBundleID("COM.NETFLIX.NETFLIX", in: apps, bundleID: \.bundleID, name: \.name),
            "com.netflix.Netflix"
        )
        XCTAssertEqual(
            ScriptCommandHelpers.resolveAppBundleID("  com.apple.TVWatchList ", in: apps, bundleID: \.bundleID, name: \.name),
            "com.apple.TVWatchList"
        )
        XCTAssertNil(
            ScriptCommandHelpers.resolveAppBundleID("   ", in: apps, bundleID: \.bundleID, name: \.name)
        )
    }

    // MARK: - Link validation

    func testValidatedLinkAcceptsSchemedURLsAndRejectsInvalidOnes() {
        XCTAssertEqual(
            ScriptCommandHelpers.validatedLink(from: "https://apple.com/tv")?.absoluteString,
            "https://apple.com/tv"
        )
        XCTAssertEqual(
            ScriptCommandHelpers.validatedLink(from: "  youtube://watch?v=dQw4w9WgXcQ \n")?.absoluteString,
            "youtube://watch?v=dQw4w9WgXcQ"
        )

        XCTAssertNil(ScriptCommandHelpers.validatedLink(from: nil))
        XCTAssertNil(ScriptCommandHelpers.validatedLink(from: ""))
        XCTAssertNil(ScriptCommandHelpers.validatedLink(from: "   "))
        XCTAssertNil(ScriptCommandHelpers.validatedLink(from: "apple.com"))
        XCTAssertNil(ScriptCommandHelpers.validatedLink(from: "not a url"))
    }
}
