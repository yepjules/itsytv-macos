import SwiftUI
import ItsytvCore
#if APPSTORE
import StoreKit
#endif

enum RemoteTab: String, CaseIterable {
    case remote = "Remote"
    case apps = "Apps"
}

/// Forgets the pairing credentials and global hotkey for an Apple TV, disconnecting if it is the active remote.
func unpairAppleTV(_ deviceID: String, manager: AppleTVManager) {
    KeychainStorage.delete(for: deviceID)
    HotkeyStorage.save(deviceID: deviceID, keys: nil)
    if manager.connectedDeviceID == deviceID {
        manager.disconnect()
    }
}

struct RemoteControlView: View {
    @Environment(AppleTVManager.self) private var manager
    @State private var selectedTab: RemoteTab = .remote
    @State private var showingKeyboard = false
    @State private var keyboardText = ""
    @State private var appSearchText = ""
    @State private var showUnpairHint = false
    @AppStorage("showAppsSearch") private var showAppsSearch = false
    #if APPSTORE
    @Environment(\.requestReview) private var requestReview
    #endif

    private var isConnected: Bool {
        manager.connectionStatus == .connected
    }

    var body: some View {
        VStack(spacing: 10) {
            // Header — always interactive
            HStack(spacing: 8) {
                Text(manager.connectedDeviceName ?? "Apple TV")
                    .font(.subheadline)
                    .lineLimit(1)
                Spacer()
                PanelMenuButton(deviceID: manager.connectedDeviceID ?? "") {
                    unpairActiveDevice()
                }
                PanelCloseButton { manager.disconnect() }
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)

            // "Taking too long?" unpair hint
            if showUnpairHint && !isConnected {
                VStack(spacing: 4) {
                    Text("Taking too long?")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Unpair this Apple TV") {
                        unpairActiveDevice()
                    }
                    .font(.caption)
                    .foregroundStyle(.red)
                    .buttonStyle(.plain)
                }
                .transition(.opacity)
                .padding(.bottom, 4)
            }

            // Controls — dimmed while connecting
            VStack(spacing: 10) {
                // Tab picker
                CapsuleSegmentPicker(
                    selection: $selectedTab,
                    options: RemoteTab.allCases.map { ($0, $0.rawValue) }
                )
                .padding(.horizontal, 8)

                // Keyboard text input (pushes content down when visible)
                if showingKeyboard && selectedTab == .remote {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ComposeAwareTextField(
                            text: $keyboardText,
                            placeholder: "Type to search...",
                            onCommittedTextChange: { committed in
                                manager.updateRemoteText(committed)
                            },
                            onSubmit: {
                                keyboardText = ""
                                showingKeyboard = false
                                manager.resetTextInputState()
                            }
                        )
                        .font(.caption)
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(Capsule().fill(Color(nsColor: DS.Colors.muted)))
                    .padding(.horizontal, 8)
                }

                // Content — remote is always rendered to maintain size
                ZStack(alignment: .top) {
                    ZStack {
                        // Remote always rendered (hidden when on apps to keep size)
                        VStack(spacing: 10) {
                            RemoteTabContent(swipeEnabled: selectedTab == .remote)
                            NowPlayingBar(isVisible: selectedTab == .remote)
                        }
                        .opacity(selectedTab == .remote ? 1 : 0)
                        .allowsHitTesting(selectedTab == .remote)

                        // Apps overlaid on top when selected
                        if selectedTab == .apps {
                            AppGridView(searchText: $appSearchText)
                                .transition(.identity)
                        }
                    }
                    .animation(nil, value: selectedTab)

                    // Floating buttons over remote content
                    if selectedTab == .remote {
                        HStack {
                            // Keyboard button
                            Button {
                                showingKeyboard.toggle()
                                if !showingKeyboard {
                                    keyboardText = ""
                                    manager.resetTextInputState()
                                }
                            } label: {
                                Image(systemName: "keyboard")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Color.secondary.opacity(0.12)))
                            }
                            .buttonStyle(.plain)
                            .shortcutHint(.keyboard, alignment: .leading, offset: CGSize(width: 28, height: 0))

                            Spacer()

                            // Power button (Control Center)
                            PowerButton {
                                manager.pressButton(.pageDown)
                            } onLongPress: {
                                manager.pressButton(.pageDown, action: .hold)
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                }
            }
            .opacity(isConnected ? 1 : 0.4)
            .allowsHitTesting(isConnected)
        }
        .onChange(of: manager.keyboardToggleCounter) { _, _ in
            showingKeyboard.toggle()
            if !showingKeyboard {
                keyboardText = ""
                manager.resetTextInputState()
            }
        }
        .onChange(of: showAppsSearch) { _, show in
            if show {
                selectedTab = .apps
            }
        }
        .task(id: manager.connectionStatus) {
            if showUnpairHint {
                withAnimation { showUnpairHint = false }
            }
            guard case .connecting = manager.connectionStatus else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, case .connecting = manager.connectionStatus else { return }
            withAnimation { showUnpairHint = true }
        }
        #if APPSTORE
        .task(id: isConnected) { await askForReviewAfterUse() }
        #endif
    }

    private func unpairActiveDevice() {
        if let deviceID = manager.connectedDeviceID {
            unpairAppleTV(deviceID, manager: manager)
        } else {
            manager.disconnect()
        }
    }

    #if APPSTORE
    /// Records a day of use and, after `ReviewPromptRule.sustainedUse` seconds of a connected remote,
    /// asks for a rating when the rule allows. The task restarts – and so is cancelled – when the
    /// connection changes or the panel closes.
    private func askForReviewAfterUse() async {
        guard isConnected else { return }
        let rule = ReviewPromptRule(defaults: .standard)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        rule.recordUse(on: Date(), version: version)
        try? await Task.sleep(for: .seconds(ReviewPromptRule.sustainedUse))
        guard !Task.isCancelled, isConnected, rule.shouldPrompt(now: Date()) else { return }
        rule.recordPrompt(now: Date())
        requestReview()
    }
    #endif
}

struct RemoteTabContent: View {
    @Environment(AppleTVManager.self) private var manager
    let swipeEnabled: Bool
    private let padding: CGFloat = 8

    var body: some View {
        let dpadSize = RemoteLayout.dpadSize
        let buttonSize = RemoteLayout.buttonSize
        let buttonGap = RemoteLayout.buttonGap

        VStack(spacing: 4) {
            // D-pad
            DPadView(
                onPress: { button, action in manager.pressButton(button, action: action) },
                size: dpadSize,
                swipeEnabled: swipeEnabled
            )
            .padding(.top, 15)

            // Buttons matching Apple TV remote layout
            VStack(spacing: buttonGap) {
                // Row 1: Back + TV/Home
                HStack(spacing: buttonGap) {
                    RemoteCircleButton(imageName: "btnBack", button: .menu, shortcut: .back, size: buttonSize) { action in
                        if action == .hold {
                            manager.pressButton(.home)
                        } else {
                            manager.pressButton(.menu, action: action)
                        }
                    }
                    RemoteCircleButton(imageName: "btnHome", button: .home, shortcut: .home, size: buttonSize) { action in
                        manager.pressButton(.home, action: action)
                    }
                }

                // Rows 2-3: Play/Pause + Mute left, Volume pill right
                HStack(alignment: .top, spacing: buttonGap) {
                    VStack(spacing: buttonGap) {
                        RemoteCircleButton(imageName: "btnPlayPause", button: .playPause, shortcut: .playPause, size: buttonSize) { action in
                            manager.pressButton(.playPause, action: action)
                        }
                        RemoteCircleButton(imageName: "btnMute", button: .siri, shortcut: .mute, size: buttonSize) { action in
                            guard action == .click else { return }
                            manager.toggleMute()
                        }
                    }

                    VolumePill(
                        width: buttonSize,
                        height: buttonSize * 2 + buttonGap,
                        onUp: { manager.pressButton(.volumeUp) },
                        onDown: { manager.pressButton(.volumeDown) }
                    )
                }
            }
        }
        .padding(.horizontal, padding)
        .padding(.bottom, 12)
    }
}

struct ErrorView: View {
    @Environment(AppleTVManager.self) private var manager
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title)
                .foregroundStyle(.orange)
            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
            Button("Dismiss") {
                manager.disconnect()
            }
            .buttonStyle(.borderedProminent)

            // A pair-verify failure means the Apple TV no longer recognizes our
            // credentials (e.g. it was reset). Offer the unpair the message asks
            // for — Dismiss alone would leave the dead pairing in place.
            Button("Unpair this Apple TV") {
                if let deviceID = manager.connectedDeviceID {
                    unpairAppleTV(deviceID, manager: manager)
                } else {
                    manager.disconnect()
                }
            }
            .font(.caption)
            .foregroundStyle(.red)
            .buttonStyle(.plain)
        }
        .padding(24)
    }
}

/// macOS blocks Itsytv's connection. The manager keeps it waiting and goes on by itself once the
/// user turns Itsytv on under Local Network.
struct LocalNetworkDeniedView: View {
    @Environment(AppleTVManager.self) private var manager

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title)
                .foregroundStyle(.orange)
            Text("Local network access is off")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            Text("Turn on Itsytv in System Settings → Privacy & Security → Local Network.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Privacy & Security") {
                SystemSettingsPane.privacySecurity.open()
            }
            .buttonStyle(.borderedProminent)
            Button("Cancel") {
                manager.disconnect()
            }
            .font(.caption)
            .buttonStyle(.plain)
        }
        .padding(24)
    }
}
