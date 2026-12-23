import AppKit
import SwiftUI
import Observation
import ServiceManagement
import os.log
import ObjectiveC
import ItsytvCore

private let log = Logger(subsystem: "com.itsytv.app", category: "Panel")

final class AppController: NSObject, NSMenuDelegate {

    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let menu = NSMenu()
    private let manager: AppleTVManager
    private let iconLoader: AppIconLoader
    private var isObserving = false
    private var panel: NSPanel?
    private var remoteWindow = RemoteWindow()
    private var keyboardMonitor: Any?
    private var clickOutsideMonitor: Any?
    private var keyHold: KeyHold?
    private var alwaysOnTopObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    private static let pendingOpenTimeout: TimeInterval = 15
    private var pendingOpen: (target: String, createdAt: Date)?
    private var pendingOpenTimer: Timer?

    init(manager: AppleTVManager, iconLoader: AppIconLoader) {
        self.manager = manager
        self.iconLoader = iconLoader
        super.init()
        setupStatusItem()
        rebuildMenu()
        startObserving()
        setupHotkeyHandler()
        manager.startScanning()
        updateNearestListening()
        observeWake()
    }

    func cleanup() {
        isObserving = false
        clearPendingOpen()
        teardownPanelObservers()
        manager.stopListeningForNearest()
        if let observer = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            wakeObserver = nil
        }
        HotkeyManager.shared.unregisterAll()
        let closingPanel = panel
        panel = nil
        remoteWindow.closed()
        closingPanel?.close()
    }

    private func setupHotkeyHandler() {
        HotkeyManager.shared.reregisterAll()
        HotkeyManager.shared.onHotkeyPressed = { [weak self] deviceID in
            guard let self else { return }
            switch self.remoteWindow.hotkey(deviceID, remoteOnCurrentDesktop: self.remoteOnCurrentDesktop) {
            case .close:
                self.manager.disconnect()
            case .open:
                self.openRemote(for: deviceID)
            }
        }
    }

    /// The remote is open and on the desktop the user is on.
    private var remoteOnCurrentDesktop: Bool {
        panel.map { $0.isVisible && $0.isOnActiveSpace } ?? false
    }

    private func setPendingOpen(_ target: String) {
        clearPendingOpen()
        pendingOpen = (target: target, createdAt: Date())
        pendingOpenTimer = Timer.scheduledTimer(withTimeInterval: Self.pendingOpenTimeout, repeats: false) { [weak self] _ in
            self?.clearPendingOpen()
        }
    }

    private func clearPendingOpen() {
        pendingOpen = nil
        pendingOpenTimer?.invalidate()
        pendingOpenTimer = nil
    }

    func openRemote(for deviceID: String? = nil) {
        clearPendingOpen()

        let targetID: String?
        if let deviceID {
            targetID = deviceID
        } else {
            // Pick the first discovered device that has stored credentials
            targetID = manager.discoveredDevices.first(where: { KeychainStorage.load(for: $0.id) != nil })?.id
        }
        let discoveredCount = manager.discoveredDevices.count
        log.debug("openRemote: targetID=\(targetID ?? "nil") discoveredCount=\(discoveredCount)")
        guard let targetID else {
            log.debug("openRemote: no targetID, returning")
            return
        }

        let matchedDevice = ScriptCommandHelpers.matchDevice(
            targetID,
            in: manager.discoveredDevices,
            id: \.id,
            name: \.name
        )
        let pickID = matchedDevice?.id ?? targetID

        // The remote for this device is already up (maybe on another desktop or
        // behind a full-screen app): bring it here instead of reconnecting into
        // a window nobody can see.
        if remoteWindow.pick(pickID, connectionOpen: manager.connectionStatus != .disconnected) == .bringForward {
            log.debug("openRemote: remote already open, bringing it to the current desktop")
            bringPanelHere()
            return
        }

        if let device = matchedDevice {
            log.debug("openRemote: device found, connecting")
            connectAndShow(device)
        } else {
            log.debug("openRemote: device not discovered yet, setting pending open target")
            setPendingOpen(targetID)
        }
    }

    private func connectAndShow(_ device: AppleTVDevice) {
        clearPendingOpen()
        // An open remote stays open and switches to this Apple TV: keep its position
        // for the Apple TV it showed, then it's this one's remote.
        let switchingDevice = panel != nil && remoteWindow.deviceID != device.id
        if remoteWindow.isOpen, remoteWindow.deviceID != device.id { savePanelPosition() }
        remoteWindow.connecting(to: device.id)
        manager.connect(to: device)
        if KeychainStorage.load(for: device.id) != nil {
            showPanel()
            if switchingDevice,
               let panel,
               let origin = savedPanelOrigin(for: device.id, panelHeight: panel.frame.height),
               isPointOnScreen(origin, panelSize: panel.frame.size) {
                panel.setFrameOrigin(origin)
            }
        }
    }

    // MARK: - Setup

    private func setupStatusItem() {
        if let button = statusItem.button {
            // A remote's clickpad: a template image in the asset catalog (vector, 18 × 18), so it takes
            // the menu bar's colour.
            let image = NSImage(named: "MenuBarIcon")
            image?.accessibilityDescription = "Itsytv"
            button.image = image
            // Handle clicks ourselves instead of attaching the menu permanently:
            // a left-click while the remote is closed jumps straight to the last
            // device, and one while it's open on another desktop brings it here;
            // right-click (or a left-click with the remote open here) shows the menu.
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        menu.delegate = self
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true

        // The remote is open but not on this desktop (another Space, a full-screen
        // app): a left-click fetches it here rather than showing the menu.
        if !wantsMenu, let panel, !panel.isOnActiveSpace || !panel.isVisible {
            bringPanelHere()
            return
        }

        // Remote closed + a reachable, paired Apple TV to open → open it directly.
        // Everything else (remote open, right-click, none reachable)
        // falls back to the dropdown, as before.
        if !wantsMenu,
           panel?.isVisible != true,
           case .disconnected = manager.connectionStatus,
           let deviceID = deviceToOpen {
            updateNearestListening(isOpening: true)
            openRemote(for: deviceID)
        } else {
            showMenu()
        }
    }

    /// The paired Apple TV Itsytv opens by itself: the nearest one, or else the last one used.
    private var deviceToOpen: String? {
        OpenNearest.deviceToOpen(nearest: manager.nearestDeviceID, last: lastPairedDeviceOnNetwork) {
            KeychainStorage.load(for: $0) != nil
        }
    }

    /// The last connected Apple TV, if it's paired and on the network right now.
    private var lastPairedDeviceOnNetwork: String? {
        guard let lastID = manager.lastConnectedDeviceID,
              KeychainStorage.load(for: lastID) != nil,
              manager.discoveredDevices.contains(where: { $0.id == lastID }) else { return nil }
        return lastID
    }

    // MARK: - Nearest Apple TV

    private func updateNearestListening(isOpening: Bool = false) {
        let pairedCount = manager.discoveredDevices.filter { KeychainStorage.load(for: $0.id) != nil }.count
        if OpenNearest.listens(
            pairedCount: pairedCount,
            disconnected: manager.connectionStatus == .disconnected,
            asksForAccess: manager.listeningAsksForAccess,
            isOpening: isOpening
        ) {
            manager.startListeningForNearest()
        } else {
            manager.stopListeningForNearest()
        }
    }

    /// The Mac may wake up in another room: forget what was heard before and listen again right away.
    private func observeWake() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.manager.stopListeningForNearest()
            self?.updateNearestListening()
        }
    }

    // MARK: - When the menu bar icon can't be seen

    /// Whether macOS hides the menu bar icon – behind the notch, or turned off in System Settings →
    /// Menu Bar (see `MenuBarIconVisibility`).
    var isIconHidden: Bool {
        let window = statusItem.button?.window
        let screen = window?.screen
        return MenuBarIconVisibility.isHidden(
            windowVisible: window?.occlusionState.contains(.visible) ?? false,
            iconFrame: window?.frame,
            screenFrame: screen?.frame,
            notchGap: MenuBarIconVisibility.notchGap(left: screen?.auxiliaryTopLeftArea,
                                                     right: screen?.auxiliaryTopRightArea))
    }

    /// Opening Itsytv again while it runs – from Spotlight, Finder or the Dock – always shows
    /// something, so a hidden icon doesn't leave the app unreachable.
    func handleReopen() {
        switch ReopenAction.decide(remoteIsOpen: panel?.isVisible == true,
                                   deviceToOpen: deviceToOpen) {
        case .focusRemote:
            bringPanelHere()
        case .openRemote(let deviceID):
            updateNearestListening(isOpening: true)
            openRemote(for: deviceID)
        case .showDevices:
            showDevices()
        }
    }

    /// The device menu – where pairing starts – under the icon, or at the top centre of the screen
    /// when the icon is hidden.
    func showDevices() {
        guard isIconHidden, let screen = NSScreen.main else { return showMenu() }
        NSApp.activate(ignoringOtherApps: true)
        let topLeft = MenuBarIconVisibility.fallbackTopLeft(visibleFrame: screen.visibleFrame,
                                                            width: DS.ControlSize.menuItemWidth)
        menu.popUp(positioning: nil, at: topLeft, in: nil)
    }

    /// Pop the status menu by temporarily attaching it, then detach on close
    /// (see `menuDidClose`) so the next click routes back to `statusItemClicked`.
    private func showMenu() {
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    private func startObserving() {
        isObserving = true
        observeManager()
    }

    private func observeManager() {
        guard isObserving else { return }
        let box = WeakBox(self)
        withObservationTracking {
            _ = manager.connectionStatus
            _ = manager.discoveredDevices.map(\.id)
            _ = manager.nearestDeviceID
        } onChange: {
            DispatchQueue.main.async {
                guard let self = box.value, self.isObserving else { return }
                self.observeManager()
                self.handleStateChange()
            }
        }
    }

    private var lastKnownStatus: ConnectionStatus = .disconnected
    private var lastKnownDeviceIDs: [String] = []
    private var lastKnownNearestID: String?
    private var pairingItem: PairingMenuItem?

    private func handleStateChange() {
        let currentStatus = manager.connectionStatus
        let currentDeviceIDs = manager.discoveredDevices.map(\.id)
        let currentNearestID = manager.nearestDeviceID

        // Fulfill pending openRemote when the target device is discovered
        if let pending = pendingOpen {
            if Date().timeIntervalSince(pending.createdAt) >= Self.pendingOpenTimeout {
                clearPendingOpen()
            } else if let device = ScriptCommandHelpers.matchDevice(
                pending.target,
                in: manager.discoveredDevices,
                id: \.id,
                name: \.name
            ) {
                clearPendingOpen()
                connectAndShow(device)
                return
            }
        }

        guard currentStatus != lastKnownStatus
            || currentDeviceIDs != lastKnownDeviceIDs
            || currentNearestID != lastKnownNearestID else { return }
        lastKnownStatus = currentStatus
        lastKnownDeviceIDs = currentDeviceIDs
        lastKnownNearestID = currentNearestID
        if currentStatus != .pairing { pairingItem = nil }
        updateNearestListening()

        switch currentStatus {
        case .disconnected:
            dismissPanel()
            rebuildMenu()
        case .connecting:
            if panel != nil {
                // Panel already open — SwiftUI will update content
            } else {
                rebuildMenu()
            }
        case .pairing:
            dismissPanel(savePosition: false)
            rebuildMenu()
        case .localNetworkDenied, .error:
            rebuildMenu()
        case .connected:
            menu.cancelTracking()
            showPanel()
        }
    }

    private var shouldShowItsyhomePromo: Bool {
        let hasDevices = !KeychainStorage.allPairedDeviceIDs().isEmpty
        let isInstalled: Bool = {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.nickustinov.itsyhome") else {
                return false
            }
            let path = url.path
            return path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/")
        }()
        return hasDevices && !isInstalled
    }

    // MARK: - Menu building

    private enum MenuRowLeading {
        case none
        case symbol(String)
        case checkmark(Bool)
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        switch manager.connectionStatus {
        case .disconnected:
            buildDeviceList()
        case .connecting:
            if panel != nil { return }
            let item = NSMenuItem(title: "Connecting...", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            // Pairing stays here until the Apple TV shows its PIN – this is the way out if it never does.
            menu.addItem(createMenuItem(title: "Cancel") { [weak self] in
                self?.manager.disconnect()
            })
        case .localNetworkDenied:
            for line in ["Local network access is off", "Turn on Itsytv under Local Network"] {
                let item = NSMenuItem(title: line, action: nil, keyEquivalent: "")
                item.isEnabled = false
                menu.addItem(item)
            }
            menu.addItem(NSMenuItem.separator())
            menu.addItem(createMenuItem(title: "Open Privacy & Security...", leading: .symbol("hand.raised")) {
                SystemSettingsPane.privacySecurity.open()
            })
            menu.addItem(createMenuItem(title: "Cancel") { [weak self] in
                self?.manager.disconnect()
            })
        case .pairing:
            // Reused across menu reopens so typed digits and the post-submit
            // spinner survive – tvOS 27 can take a while to confirm the PIN.
            let pairing = pairingItem ?? PairingMenuItem(manager: manager)
            pairingItem = pairing
            menu.addItem(pairing)
        case .error(let message):
            let errorItem = NSMenuItem(title: message, action: nil, keyEquivalent: "")
            errorItem.isEnabled = false
            menu.addItem(errorItem)
            menu.addItem(NSMenuItem.separator())
            let dismissItem = createMenuItem(title: "Dismiss") { [weak self] in
                self?.manager.disconnect()
            }
            menu.addItem(dismissItem)
        case .connected:
            buildDeviceList()
        }

        switch manager.connectionStatus {
        case .pairing, .connecting:
            break
        default:
            menu.addItem(NSMenuItem.separator())
            #if !APPSTORE
            if shouldShowItsyhomePromo {
                menu.addItem(createItsyhomePromoItem())
                menu.addItem(NSMenuItem.separator())
            }
            #endif
            let loginItem = createMenuItem(
                title: "Launch at login",
                leading: .checkmark(SMAppService.mainApp.status == .enabled)
            ) {
                do {
                    if SMAppService.mainApp.status == .enabled {
                        try SMAppService.mainApp.unregister()
                    } else {
                        try SMAppService.mainApp.register()
                    }
                } catch {
                    log.error("Failed to toggle login item: \(error.localizedDescription)")
                }
            }
            menu.addItem(loginItem)
            menu.addItem(createMenuItem(title: "Show in Dock", leading: .checkmark(DockIcon.isOn)) {
                DockIcon.set(!DockIcon.isOn)
            })
            #if !APPSTORE
            let updateItem = createMenuItem(title: "Check for updates...", leading: .symbol("arrow.triangle.2.circlepath")) {
                UpdateChecker.check()
            }
            menu.addItem(updateItem)
            #endif
            let quitItem = createMenuItem(title: "Quit", leading: .symbol("power")) {
                NSApplication.shared.terminate(nil)
            }
            menu.addItem(quitItem)
        }
    }

    private func buildDeviceList() {
        if manager.discoveredDevices.isEmpty {
            let scanning = NSMenuItem(title: "Scanning for devices...", action: nil, keyEquivalent: "")
            scanning.isEnabled = false
            menu.addItem(scanning)
        } else {
            let sorted = manager.discoveredDevices.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            let nearestID = manager.nearestDeviceID
            for device in sorted {
                let isPaired = KeychainStorage.load(for: device.id) != nil
                let item = createDeviceItem(device: device, isPaired: isPaired, isNearest: device.id == nearestID)
                menu.addItem(item)
            }
        }
    }

    private func createDeviceItem(device: AppleTVDevice, isPaired: Bool, isNearest: Bool) -> NSMenuItem {
        let height = DS.ControlSize.menuItemHeight
        let width = DS.ControlSize.menuItemWidth

        let containerView = HighlightingMenuItemView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        containerView.closesMenuOnAction = isPaired

        // Icon (green for paired devices)
        let iconSize = DS.ControlSize.iconMedium
        let iconY = (height - iconSize) / 2
        let iconView = NSImageView(frame: NSRect(x: DS.Spacing.md, y: iconY, width: iconSize, height: iconSize))
        iconView.image = NSImage(systemSymbolName: "appletv.fill", accessibilityDescription: nil)
        iconView.contentTintColor = isPaired ? .systemGreen : DS.Colors.iconForeground
        iconView.imageScaling = .scaleProportionallyUpOrDown
        containerView.addSubview(iconView)

        // Hotkey (right-aligned, for paired devices with assigned hotkey)
        let rightPadding: CGFloat = 20
        var labelRightEdge = width - rightPadding
        if isPaired, let keys = HotkeyStorage.load(deviceID: device.id) {
            let hotkeyFont = NSFont.menuFont(ofSize: 13)
            let hotkeyStr = keys.displayString
            let hotkeyAttr = NSAttributedString(string: hotkeyStr, attributes: [.font: hotkeyFont])
            let hotkeyTextSize = hotkeyAttr.size()
            let hotkeyW = ceil(hotkeyTextSize.width) + 4
            let hotkeyX = width - rightPadding - hotkeyW
            let hotkeyY = (height - hotkeyTextSize.height) / 2

            let hotkeyLabel = NSTextField(labelWithString: hotkeyStr)
            hotkeyLabel.frame = NSRect(x: hotkeyX, y: hotkeyY, width: hotkeyW, height: hotkeyTextSize.height)
            hotkeyLabel.font = hotkeyFont
            hotkeyLabel.textColor = .tertiaryLabelColor
            containerView.addSubview(hotkeyLabel)
            labelRightEdge = hotkeyX - DS.Spacing.sm
        }

        // Marks the nearest Apple TV (right-aligned, before the hotkey)
        if isNearest {
            let nearestX = labelRightEdge - iconSize
            let nearestView = NSImageView(frame: NSRect(x: nearestX, y: iconY, width: iconSize, height: iconSize))
            nearestView.image = NSImage(systemSymbolName: "location.fill", accessibilityDescription: "Nearest")?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .regular))
            nearestView.contentTintColor = .tertiaryLabelColor
            nearestView.imageScaling = .scaleNone
            containerView.addSubview(nearestView)
            labelRightEdge = nearestX - DS.Spacing.sm
        }

        // Name label
        let labelX = DS.Spacing.md + iconSize + DS.Spacing.sm
        let labelY = (height - 17) / 2
        let labelWidth = labelRightEdge - labelX
        let nameLabel = NSTextField(labelWithString: device.name)
        nameLabel.frame = NSRect(x: labelX, y: labelY, width: labelWidth, height: 17)
        nameLabel.font = DS.Typography.label
        nameLabel.textColor = DS.Colors.foreground
        nameLabel.lineBreakMode = .byTruncatingTail
        containerView.addSubview(nameLabel)

        containerView.onAction = { [weak self] in
            self?.openRemote(for: device.id)
        }

        let item = NSMenuItem(title: device.name, action: nil, keyEquivalent: "")
        item.view = containerView
        return item
    }

    private func createMenuItem(title: String, leading: MenuRowLeading = .none, action: @escaping () -> Void) -> NSMenuItem {
        let height = DS.ControlSize.menuItemHeight
        let width = DS.ControlSize.menuItemWidth

        let containerView = HighlightingMenuItemView(frame: NSRect(x: 0, y: 0, width: width, height: height))

        let iconSize = DS.ControlSize.iconMedium
        let iconY = (height - iconSize) / 2
        var labelX = DS.Spacing.md

        switch leading {
        case .none:
            break
        case .symbol(let symbolName):
            let iconView = NSImageView(frame: NSRect(x: DS.Spacing.md, y: iconY, width: iconSize, height: iconSize))
            iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            iconView.contentTintColor = DS.Colors.iconForeground
            iconView.imageScaling = .scaleProportionallyUpOrDown
            containerView.addSubview(iconView)
            labelX = DS.Spacing.md + iconSize + DS.Spacing.sm
        case .checkmark(let isOn):
            let checkmark = NSTextField(labelWithString: isOn ? "✓" : "")
            checkmark.frame = NSRect(x: DS.Spacing.md, y: iconY, width: iconSize, height: iconSize)
            checkmark.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            checkmark.textColor = DS.Colors.foreground
            checkmark.alignment = .center
            containerView.addSubview(checkmark)
            labelX = DS.Spacing.md + iconSize + DS.Spacing.sm
        }

        let labelY = (height - 17) / 2
        let labelWidth = width - labelX - DS.Spacing.md
        let nameLabel = NSTextField(labelWithString: title)
        nameLabel.frame = NSRect(x: labelX, y: labelY, width: labelWidth, height: 17)
        nameLabel.font = DS.Typography.label
        nameLabel.textColor = DS.Colors.foreground
        nameLabel.lineBreakMode = .byTruncatingTail
        containerView.addSubview(nameLabel)

        containerView.onAction = action

        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.view = containerView
        return item
    }

    private func createItsyhomePromoItem() -> NSMenuItem {
        let width = DS.ControlSize.menuItemWidth
        let height: CGFloat = 64

        let containerView = ItsyhomePromoView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        containerView.onAction = {
            if let url = URL(string: "macappstore://apps.apple.com/app/itsyhome/id6758070650") {
                NSWorkspace.shared.open(url)
            }
        }

        let item = NSMenuItem(title: "Itsyhome", action: nil, keyEquivalent: "")
        item.view = containerView
        return item
    }

    // MARK: - Panel

    private func showPanel() {
        if panel != nil {
            // Never silently do nothing: an existing panel may be on another desktop.
            bringPanelHere()
            return
        }

        let panelContent = PanelContentView()
            .environment(manager)
            .environment(iconLoader)

        let hostingView = ArrowCursorHostingView(rootView: panelContent)
        hostingView.safeAreaRegions = []
        hostingView.translatesAutoresizingMaskIntoConstraints = false

        // Vibrancy view as the contentView itself
        let cornerRadius: CGFloat = 16
        let edgeLength = 2.0 * cornerRadius + 1.0
        let maskImage = NSImage(size: NSSize(width: edgeLength, height: edgeLength), flipped: false) { rect in
            let bezierPath = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
            NSColor.black.set()
            bezierPath.fill()
            return true
        }
        maskImage.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        maskImage.resizingMode = .stretch

        let vibrancy = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 176, height: 400))
        vibrancy.material = .menu
        vibrancy.state = .active
        vibrancy.maskImage = maskImage
        vibrancy.addSubview(hostingView)

        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: vibrancy.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: vibrancy.bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: vibrancy.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: vibrancy.trailingAnchor),
        ])

        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 176, height: 400),
            styleMask: [.nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = vibrancy
        let alwaysOnTop = UserDefaults.standard.object(forKey: "alwaysOnTop") as? Bool ?? true
        panel.isFloatingPanel = alwaysOnTop
        panel.level = alwaysOnTop ? .statusBar : .normal
        panel.hidesOnDeactivate = false
        // .moveToActiveSpace: ordering the panel front pulls it onto the desktop
        // the user is on, instead of switching away or staying invisible.
        panel.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        if !alwaysOnTop {
            panel.styleMask.remove(.nonactivatingPanel)
            panel.syncActivationBehavior()
        }
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.hasShadow = true

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        // Position after makeKeyAndOrderFront — AppKit constrains the
        // frame during ordering for .statusBar level panels, so we must
        // set the origin after the window is on screen.
        if let origin = savedPanelOrigin(panelHeight: panel.frame.height), isPointOnScreen(origin, panelSize: panel.frame.size) {
            log.info("showPanel: using saved origin (\(origin.x), \(origin.y))")
            panel.setFrameOrigin(origin)
        } else if !isIconHidden, let buttonFrame = statusItem.button?.window?.frame {
            let x = buttonFrame.midX - 88
            let y = buttonFrame.minY - panel.frame.height
            log.info("showPanel: using status bar fallback (\(x), \(y))")
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        } else if let screen = NSScreen.main {
            // The icon is hidden (notch, or turned off in System Settings → Menu Bar).
            let topLeft = MenuBarIconVisibility.fallbackTopLeft(visibleFrame: screen.visibleFrame, width: panel.frame.width)
            log.info("showPanel: icon hidden, using top centre (\(topLeft.x), \(topLeft.y))")
            panel.setFrameOrigin(NSPoint(x: topLeft.x, y: topLeft.y - panel.frame.height))
        } else {
            log.warning("showPanel: no saved origin and no status bar button frame")
        }

        self.panel = panel
        if let deviceID = manager.connectedDeviceID { remoteWindow.opened(for: deviceID) }
        installKeyboardMonitor()
        installClickOutsideMonitor()

        // Observe "Always on top" toggle changes while panel is open
        var lastAlwaysOnTop = alwaysOnTop
        alwaysOnTopObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, let panel = self.panel else { return }
            let onTop = UserDefaults.standard.object(forKey: "alwaysOnTop") as? Bool ?? true
            guard onTop != lastAlwaysOnTop else { return }
            lastAlwaysOnTop = onTop
            panel.isFloatingPanel = onTop
            panel.level = onTop ? .statusBar : .normal
            if onTop {
                panel.styleMask.insert(.nonactivatingPanel)
            } else {
                panel.styleMask.remove(.nonactivatingPanel)
            }
            panel.syncActivationBehavior()
            if !onTop {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
            }
        }
    }

    /// Show the already-open remote on the current desktop, in front.
    private func bringPanelHere() {
        guard let panel else { return }
        if !panel.isOnActiveSpace || !panel.isVisible {
            log.debug("bringPanelHere: panel was off this desktop (onActiveSpace=\(panel.isOnActiveSpace) visible=\(panel.isVisible))")
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        if !isPointOnScreen(panel.frame.origin, panelSize: panel.frame.size), let screen = NSScreen.main {
            let topLeft = MenuBarIconVisibility.fallbackTopLeft(visibleFrame: screen.visibleFrame, width: panel.frame.width)
            panel.setFrameOrigin(NSPoint(x: topLeft.x, y: topLeft.y - panel.frame.height))
        }
    }

    private func teardownPanelObservers() {
        removeKeyboardMonitor()
        removeClickOutsideMonitor()
        if let observer = alwaysOnTopObserver {
            NotificationCenter.default.removeObserver(observer)
            alwaysOnTopObserver = nil
        }
    }

    private func dismissPanel(savePosition: Bool = true) {
        teardownPanelObservers()
        if savePosition { savePanelPosition() }
        let closingPanel = panel
        panel = nil
        remoteWindow.closed()
        closingPanel?.close()
    }

    private func savePanelPosition() {
        guard let frame = panel?.frame else {
            log.debug("save: no panel frame")
            return
        }
        guard let deviceID = remoteWindow.deviceID else {
            log.debug("save: the remote shows no Apple TV")
            return
        }
        // Save top-left corner (x, maxY) — the visual anchor point.
        // AppKit origin is bottom-left, but top-left stays stable
        // regardless of panel height changes from SwiftUI layout.
        let dict: [String: CGFloat] = ["x": frame.minX, "topY": frame.maxY]
        UserDefaults.standard.set(dict, forKey: "panelOrigin_\(deviceID)")
        log.info("save: topLeft (\(frame.minX), \(frame.maxY)) for device \(deviceID)")
    }

    private func savedPanelOrigin(for deviceID: String? = nil, panelHeight: CGFloat) -> NSPoint? {
        guard let deviceID = deviceID ?? manager.connectedDeviceID else {
            log.debug("restore: no connectedDeviceID")
            return nil
        }
        let key = "panelOrigin_\(deviceID)"
        guard let dict = UserDefaults.standard.dictionary(forKey: key) else {
            log.debug("restore: no saved value for key \(key)")
            return nil
        }
        guard let x = dict["x"] as? CGFloat, let topY = dict["topY"] as? CGFloat else {
            log.debug("restore: bad dict format: \(dict)")
            return nil
        }
        // Convert top-left back to AppKit bottom-left origin
        let origin = NSPoint(x: x, y: topY - panelHeight)
        log.info("restore: topLeft (\(x), \(topY)) → origin (\(origin.x), \(origin.y)) for device \(deviceID)")
        return origin
    }

    private func isPointOnScreen(_ origin: NSPoint, panelSize: NSSize) -> Bool {
        let panelRect = NSRect(origin: origin, size: panelSize)
        let onScreen = NSScreen.screens.contains { $0.visibleFrame.intersects(panelRect) }
        log.info("onScreen check: (\(origin.x), \(origin.y)) size \(panelSize.width)x\(panelSize.height) → \(onScreen)")
        return onScreen
    }

    private func installKeyboardMonitor() {
        removeKeyboardMonitor()
        keyboardMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            // Only keys typed into the remote itself – not into the shortcuts window or Settings.
            guard let self, let panel = self.panel, panel.isVisible, event.window === panel else { return event }
            let handled = event.type == .keyUp ? self.handleRemoteKeyUp(event) : self.handleRemoteKeyDown(event)
            return handled ? nil : event
        }
    }

    private func removeKeyboardMonitor() {
        if let monitor = keyboardMonitor {
            NSEvent.removeMonitor(monitor)
            keyboardMonitor = nil
        }
        releaseHeldKey(reason: "monitor removed")
    }

    /// "Close when clicking outside" (`CloseOnClickOutside`). A global monitor only sees clicks
    /// in other apps. It needs no Accessibility permission – that's only for watching keys.
    private func installClickOutsideMonitor() {
        removeClickOutsideMonitor()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self,
                  CloseOnClickOutside(defaults: .standard).closes(remoteOnCurrentDesktop: self.remoteOnCurrentDesktop)
            else { return }
            log.info("click outside: closing the remote")
            self.manager.disconnect()
        }
    }

    private func removeClickOutsideMonitor() {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }

    // MARK: - Held keys

    /// Back, TV, Select and Play/Pause are held for real, like on the Siri Remote:
    /// key down sends "button down" to the Apple TV, key up sends "button up", and
    /// tvOS itself decides between a click and a hold (hold Back → Home screen,
    /// hold TV → Control Center, hold Select → context menu). macOS key repeat is
    /// swallowed so a held key never turns into a burst of clicks.
    private struct KeyHold {
        let keyCode: UInt16
        let button: CompanionButton
        let start: Date
        let watchdog: Timer
    }

    /// Never leave a button stuck down on the Apple TV if the key-up gets lost.
    private static let maxKeyHold: TimeInterval = 8

    private func beginKeyHold(_ button: CompanionButton, keyCode: UInt16) {
        releaseHeldKey(reason: "new key")
        let watchdog = Timer.scheduledTimer(withTimeInterval: Self.maxKeyHold, repeats: false) { [weak self] _ in
            self?.releaseHeldKey(reason: "watchdog")
        }
        keyHold = KeyHold(keyCode: keyCode, button: button, start: Date(), watchdog: watchdog)
        log.info("key: \(String(describing: button), privacy: .public) down")
        manager.pressDown(button)
    }

    private func releaseHeldKey(reason: String) {
        guard let hold = keyHold else { return }
        keyHold = nil
        hold.watchdog.invalidate()
        let held = Date().timeIntervalSince(hold.start)
        log.info("key: \(String(describing: hold.button), privacy: .public) up after \(held, format: .fixed(precision: 2), privacy: .public)s (\(reason, privacy: .public))")
        manager.release(hold.button)
    }

    private func handleRemoteKeyUp(_ event: NSEvent) -> Bool {
        guard let hold = keyHold, hold.keyCode == event.keyCode else { return false }
        releaseHeldKey(reason: "key up")
        return true
    }

    private func handleRemoteKeyDown(_ event: NSEvent) -> Bool {
        guard let shortcut = RemoteShortcut.match(event) else { return false }
        // ⌘ shortcuts work even when text input is focused; plain keys go to the field
        if !shortcut.usesCommand && isTextInputFocused { return false }

        switch shortcut {
        case .close:
            manager.disconnect()
        case .keyboard:
            manager.keyboardToggleCounter &+= 1
        case .appSearch:
            let key = "showAppsSearch"
            UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: key), forKey: key)
        case .mute:
            manager.toggleMute()
            manager.triggerKeyboardBlink(.siri)
        default:
            guard let button = shortcut.companionButton else { return false }
            if shortcut.hasHoldAction {
                if event.isARepeat {
                    log.debug("key: repeat swallowed")
                } else {
                    beginKeyHold(button, keyCode: event.keyCode)
                }
            } else {
                log.info("key: \(String(describing: button), privacy: .public) click")
                // Arrows and volume keep key repeat: holding them scrolls / keeps changing volume.
                manager.pressButton(button)
                manager.triggerKeyboardBlink(button)
            }
        }
        return true
    }

    /// Field editor, NSTextField or SwiftUI text in the panel has focus.
    private var isTextInputFocused: Bool {
        var responder: NSResponder? = panel?.firstResponder
        while let current = responder {
            if current is NSText || current is NSTextField { return true }
            responder = current.nextResponder
        }
        return false
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        clearPendingOpen()
        manager.refreshScanning()
        rebuildMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        // Detach so the next status-item click routes to `statusItemClicked`
        // rather than re-opening the menu automatically.
        statusItem.menu = nil
    }
}

// MARK: - Key-capable panel

private final class WeakBox<T: AnyObject>: @unchecked Sendable {
    weak var value: T?
    init(_ value: T) { self.value = value }
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

extension NSPanel {
    /// Sync the WindowServer activation tag after changing `.nonactivatingPanel`.
    /// AppKit bug: toggling the style mask flag alone does not update the
    /// underlying `kCGSPreventsActivationTagBit` tag (FB16484811).
    func syncActivationBehavior() {
        #if !APPSTORE
        let prevents = styleMask.contains(.nonactivatingPanel)
        let sel = Selector(("_setPreventsActivation:"))
        guard let method = class_getMethodImplementation(type(of: self), sel) else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, ObjCBool) -> Void
        let fn = unsafeBitCast(method, to: Fn.self)
        fn(self, sel, ObjCBool(prevents))
        #endif
    }
}

// MARK: - Arrow cursor hosting view

private final class ArrowCursorHostingView<Content: View>: NSHostingView<Content> {
    override func resetCursorRects() {
        discardCursorRects()
        addCursorRect(bounds, cursor: .arrow)
    }

    override func addCursorRect(_ rect: NSRect, cursor: NSCursor) {
        super.addCursorRect(rect, cursor: .arrow)
    }
}

struct PanelContentView: View {
    @Environment(AppleTVManager.self) private var manager

    var body: some View {
        VStack(spacing: 0) {
            switch manager.connectionStatus {
            case .connecting, .connected:
                RemoteControlView()
            case .localNetworkDenied:
                LocalNetworkDeniedView()
            case .error(let message):
                ErrorView(message: message)
            default:
                EmptyView()
            }
        }
        .frame(width: 176)
    }
}

// MARK: - NSWindowDelegate

extension AppController: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        // Key-up goes to whichever window is key now – let go of the button.
        if (notification.object as? NSPanel) === panel { releaseHeldKey(reason: "panel lost focus") }
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSPanel) === panel {
            teardownPanelObservers()
            savePanelPosition()
            panel = nil
            remoteWindow.closed()
            if manager.connectionStatus != .disconnected {
                manager.disconnect()
            }
        }
    }
}
