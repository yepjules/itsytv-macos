import SwiftUI
import ServiceManagement
import ItsytvCore

struct SettingsView: View {
    @Environment(AppleTVManager.self) private var manager
    @AppStorage(DockIcon.key) private var showInDock = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var pairedIDs = KeychainStorage.allPairedDeviceIDs()
    #if !APPSTORE
    @ObservedObject private var updates = UpdateChecker.shared
    #endif

    var body: some View {
        Form {
            Section("Paired devices") {
                if pairedIDs.isEmpty {
                    Text("No paired devices")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(pairedIDs, id: \.self) { id in
                        HStack {
                            Image(systemName: "appletv.fill")
                            if let name = manager.discoveredDevices.first(where: { $0.id == id })?.name {
                                Text(name)
                            } else {
                                Text("Apple TV")
                                Text("not on the network")
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            // As the remote's own Unpair: forget the pairing, clear hotkey, drop connection.
                            Button("Unpair") {
                                unpairAppleTV(id, manager: manager)
                                pairedIDs = KeychainStorage.allPairedDeviceIDs()
                            }
                            .foregroundStyle(.red)
                        }
                    }
                }
            }
            Section("General") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        let isEnabled = SMAppService.mainApp.status == .enabled
                        guard on != isEnabled else { return }
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                // Reachable from the app menu once Itsytv is in the Dock.
                Toggle("Show in Dock", isOn: $showInDock)
                    .onChange(of: showInDock) { _, _ in DockIcon.apply() }
                #if !APPSTORE
                Toggle("Automatically check for updates", isOn: $updates.automaticallyChecksForUpdates)
                LabeledContent("Software updates") {
                    Button("Check for updates...") {
                        updates.checkForUpdates()
                    }
                    .disabled(!updates.canCheckForUpdates)
                }
                #endif
            }
        }
        .formStyle(.grouped)
        .frame(width: 400, height: 300)
        .onAppear { refresh() }
        .onChange(of: manager.connectionStatus) { _, _ in refresh() }
    }

    private func refresh() {
        pairedIDs = KeychainStorage.allPairedDeviceIDs()
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
