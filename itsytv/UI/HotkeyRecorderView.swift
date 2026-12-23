import AppKit
import SwiftUI

struct PanelMenuButton: View {
    let deviceID: String
    let onUnpair: () -> Void
    @AppStorage("alwaysOnTop") private var alwaysOnTop = true
    @AppStorage(CloseOnClickOutside.key) private var closeOnClickOutside = false
    @AppStorage("showAppsSearch") private var showAppsSearch = false
    @AppStorage("showShortcutHints") private var showShortcutHints = false
    @AppStorage("showArtwork") private var showArtwork = true
    @State private var showingHotkeyRecorder = false
    @State private var currentHotkey: ShortcutKeys?

    var body: some View {
        Menu {
            Toggle("Always on top", isOn: $alwaysOnTop)
            Toggle("Close when clicking outside", isOn: $closeOnClickOutside)
            Toggle("Show app search", isOn: $showAppsSearch)
            Toggle("Show artwork", isOn: $showArtwork)
            Divider()
            Toggle("Show shortcut hints", isOn: $showShortcutHints)
            Button("Keyboard shortcuts…") {
                ShortcutsWindow.show(beside: NSApp.keyWindow)
            }
            Divider()
            Button(hotkeyButtonTitle) {
                showingHotkeyRecorder = true
            }
            .disabled(deviceID.isEmpty)
            if !deviceID.isEmpty, currentHotkey != nil {
                Button("Remove hotkey", role: .destructive) {
                    HotkeyStorage.save(deviceID: deviceID, keys: nil)
                    currentHotkey = nil
                }
            }
            Divider()
            Button("Unpair", role: .destructive, action: onUnpair)
        } label: {
            ZStack {
                Circle()
                    .fill(Color.secondary.opacity(0.15))
                    .frame(width: 20, height: 20)
                Image(systemName: "ellipsis")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .popover(isPresented: $showingHotkeyRecorder) {
            ShortcutRecorderView(deviceID: deviceID) { keys in
                currentHotkey = keys
                showingHotkeyRecorder = false
            }
        }
        .onAppear {
            currentHotkey = deviceID.isEmpty ? nil : HotkeyStorage.load(deviceID: deviceID)
        }
        .onChange(of: deviceID) { _, newID in
            currentHotkey = newID.isEmpty ? nil : HotkeyStorage.load(deviceID: newID)
        }
    }

    private var hotkeyButtonTitle: String {
        if let keys = currentHotkey {
            return "Change hotkey (\(keys.displayString))"
        }
        return "Assign hotkey..."
    }
}

struct ShortcutRecorderView: View {
    let deviceID: String
    let onRecorded: (ShortcutKeys?) -> Void
    @State private var isRecording = false
    @State private var recordedKeys: ShortcutKeys?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 12) {
            Text(displayText)
                .font(.system(.title2, design: .monospaced))
                .foregroundStyle(isRecording && recordedKeys == nil ? .secondary : .primary)
                .frame(minWidth: 100, minHeight: 30)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.15))
                .cornerRadius(8)

            Text("Use ⌘, ⌥, ⌃, ⇧ with a key")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 12) {
                Button("Cancel") {
                    onRecorded(deviceID.isEmpty ? nil : HotkeyStorage.load(deviceID: deviceID))
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    guard !deviceID.isEmpty, let keys = recordedKeys else { return }
                    if HotkeyStorage.save(deviceID: deviceID, keys: keys) {
                        errorMessage = nil
                        onRecorded(keys)
                    } else {
                        errorMessage = "Shortcut is already in use"
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(deviceID.isEmpty || recordedKeys == nil)
            }
        }
        .padding(20)
        .frame(width: 220)
        .background(ShortcutRecorderHelper(isRecording: $isRecording, recordedKeys: $recordedKeys))
        .onChange(of: recordedKeys) { _, _ in
            errorMessage = nil
        }
        .onAppear {
            isRecording = true
            errorMessage = nil
            recordedKeys = deviceID.isEmpty ? nil : HotkeyStorage.load(deviceID: deviceID)
        }
        .onDisappear {
            isRecording = false
        }
    }

    private var displayText: String {
        if let keys = recordedKeys {
            return keys.displayString
        }
        return isRecording ? "Press keys..." : "None"
    }
}

struct ShortcutRecorderHelper: NSViewRepresentable {
    @Binding var isRecording: Bool
    @Binding var recordedKeys: ShortcutKeys?

    func makeNSView(context: Context) -> ShortcutRecorderNSView {
        let view = ShortcutRecorderNSView()
        view.onShortcutRecorded = { keys in
            recordedKeys = keys
        }
        return view
    }

    func updateNSView(_ nsView: ShortcutRecorderNSView, context: Context) {
        nsView.isRecording = isRecording
    }
}

final class ShortcutRecorderNSView: NSView {
    var isRecording = false
    var onShortcutRecorded: ((ShortcutKeys) -> Void)?
    private var monitor: Any?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            setupMonitor()
        } else {
            removeMonitor()
        }
    }

    private func setupMonitor() {
        removeMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isRecording else { return event }

            guard let keys = HotkeyManager.recordedGlobalHotkey(
                modifiers: event.modifierFlags,
                keyCode: event.keyCode
            ) else { return event }

            DispatchQueue.main.async {
                self.onShortcutRecorded?(keys)
            }
            return nil
        }
    }

    private func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        removeMonitor()
    }
}

struct PanelCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(width: 28, height: 28)
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Close remote (\(RemoteShortcut.close.label))")
    }
}
