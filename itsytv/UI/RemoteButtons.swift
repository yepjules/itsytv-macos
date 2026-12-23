import SwiftUI
import ItsytvCore

/// Shared geometry constants for the remote control layout and its shortcuts preview.
enum RemoteLayout {
    static let dpadSize: CGFloat = 150
    static let buttonSize: CGFloat = 60
    static let buttonGap: CGFloat = 12
}

// MARK: - Native gesture handler (no 300ms SwiftUI tap disambiguation delay)

private struct RemoteButtonGesture: NSViewRepresentable {
    let onInput: (InputAction) -> Void

    func makeNSView(context: Context) -> RemoteButtonGestureNSView {
        let view = RemoteButtonGestureNSView()
        view.onInput = onInput
        return view
    }

    func updateNSView(_ nsView: RemoteButtonGestureNSView, context: Context) {
        nsView.onInput = onInput
    }
}

private class RemoteButtonGestureNSView: NSView {
    var onInput: ((InputAction) -> Void)?
    private var holdTimer: Timer?
    private var holdFired = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            holdTimer?.invalidate()
            holdTimer = nil
        }
    }

    deinit {
        holdTimer?.invalidate()
    }

    override func mouseDown(with event: NSEvent) {
        holdFired = false
        holdTimer?.invalidate()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.holdFired = true
            self.onInput?(.hold)
        }
    }

    override func mouseUp(with event: NSEvent) {
        holdTimer?.invalidate()
        holdTimer = nil
        guard !holdFired else { return }
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onInput?(.click)
    }
}

/// Transparent layer over the D-pad that turns a precise trackpad / Magic Mouse
/// swipe into the core's real-time touch stream — the macOS analogue of the
/// iOS pan-over-dpad gesture. It listens via a local `.scrollWheel` monitor
/// rather than the responder chain, so it never intercepts the button clicks
/// layered beneath it; a swipe is only claimed while the cursor is over the pad.
private struct DPadSwipeCapture: NSViewRepresentable {
    let isEnabled: Bool
    let onBegan: () -> Void
    let onChanged: (CGPoint) -> Void
    let onEnded: (CGPoint, CGPoint) -> Void

    func makeNSView(context: Context) -> DPadSwipeCaptureView {
        let view = DPadSwipeCaptureView()
        view.isEnabled = isEnabled
        view.onBegan = onBegan
        view.onChanged = onChanged
        view.onEnded = onEnded
        return view
    }

    func updateNSView(_ nsView: DPadSwipeCaptureView, context: Context) {
        nsView.isEnabled = isEnabled
        nsView.onBegan = onBegan
        nsView.onChanged = onChanged
        nsView.onEnded = onEnded
    }

    static func dismantleNSView(_ nsView: DPadSwipeCaptureView, coordinator: ()) {
        nsView.teardown()
    }
}

private final class DPadSwipeCaptureView: NSView {
    var isEnabled = true {
        didSet {
            if !isEnabled { end() }
        }
    }
    var onBegan: (() -> Void)?
    var onChanged: ((CGPoint) -> Void)?
    var onEnded: ((CGPoint, CGPoint) -> Void)?

    // Apple TV touch surface is direct-manipulation: a swipe up should move the
    // highlight up. macOS reports a swipe-up as a positive `scrollingDeltaY`,
    // but the core treats positive translation.y as downward, so vertical is
    // inverted. Flip either constant if a swipe navigates the wrong way.
    private let invertVertical = false
    private let invertHorizontal = false

    // Scales raw scroll deltas before they drive the touch stream. Lower = less
    // sensitive; tune to taste. Applied to both translation and release velocity
    // so the inertia after a flick stays proportional.
    private let sensitivity: CGFloat = 0.25

    private var monitor: Any?
    private var active = false
    private var translation: CGPoint = .zero
    private var velocity: CGPoint = .zero
    private var lastMoveTime: TimeInterval = 0

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { installMonitor() } else { teardown() }
    }

    deinit { teardown() }

    func teardown() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func installMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handle(event) ?? event
        }
    }

    private func cursorIsOverDPad(_ event: NSEvent) -> Bool {
        guard let window, event.window === window else { return false }
        return convert(bounds, to: nil).contains(event.locationInWindow)
    }

    /// Returns `nil` to swallow the event (so it never scrolls anything beneath
    /// the pad), or the event to let it propagate normally.
    private func handle(_ event: NSEvent) -> NSEvent? {
        // Only precise gestures (trackpad / Magic Mouse) act as swipes; a
        // classic notched wheel keeps its normal behaviour.
        guard isEnabled else { return event }
        guard event.hasPreciseScrollingDeltas else { return event }
        guard active || cursorIsOverDPad(event) else { return event }

        // `scrollingDelta*` is pre-inverted to match the system "Natural scrolling"
        // setting; `isDirectionInvertedFromDevice` is true exactly when that has
        // been applied. Normalize so the swipe always tracks the finger
        // (content-following, like the Apple TV touch surface) regardless of it.
        let naturalize: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        let dx = event.scrollingDeltaX * naturalize * (invertHorizontal ? -1 : 1) * sensitivity
        let dy = event.scrollingDeltaY * naturalize * (invertVertical ? -1 : 1) * sensitivity

        switch event.phase {
        case .began:
            begin()
            apply(dx: dx, dy: dy, timestamp: event.timestamp)
        case .changed:
            if !active { begin() }
            apply(dx: dx, dy: dy, timestamp: event.timestamp)
        case .ended, .cancelled:
            end()
        default:
            // Momentum (phase == []) arrives after the fingers lift; the core
            // runs its own inertia from the release velocity, so drop it.
            return cursorIsOverDPad(event) ? nil : event
        }
        return nil
    }

    private func begin() {
        active = true
        translation = .zero
        velocity = .zero
        lastMoveTime = 0
        onBegan?()
    }

    private func apply(dx: CGFloat, dy: CGFloat, timestamp: TimeInterval) {
        guard active else { return }
        translation.x += dx
        translation.y += dy
        if lastMoveTime > 0 {
            let dt = max(timestamp - lastMoveTime, 1.0 / 1000)
            velocity = CGPoint(x: dx / dt, y: dy / dt)
        }
        lastMoveTime = timestamp
        onChanged?(translation)
    }

    private func end() {
        guard active else { return }
        active = false
        onEnded?(translation, velocity)
    }
}

struct DPadView: View {
    @Environment(AppleTVManager.self) private var manager
    let onPress: (CompanionButton, InputAction) -> Void
    let size: CGFloat
    let swipeEnabled: Bool
    @State private var blinkOpacity: Double = 0

    private static let dpadButtons: Set<CompanionButton> = [.up, .down, .left, .right, .select]

    private func press(_ button: CompanionButton, _ action: InputAction) {
        blink()
        onPress(button, action)
    }

    private func blink() {
        blinkOpacity = 0.25
        withAnimation(.easeOut(duration: 0.2)) { blinkOpacity = 0 }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(nsColor: DS.Colors.remoteButton))
                .frame(width: size, height: size)

            // Center select button — larger, subtly distinct from outer ring
            Circle()
                .fill(Color(nsColor: DS.Colors.remoteButtonForeground).opacity(0.08))
                .frame(width: size * 0.5, height: size * 0.5)
                .overlay(Circle().fill(.white.opacity(manager.heldButton == .select ? 0.22 : 0)).allowsHitTesting(false))
                .overlay(RemoteButtonGesture { action in press(.select, action) })
                .shortcutHint(.select)
                .help(RemoteShortcut.select.label)

            // Direction dots
            VStack {
                DPadDot(shortcut: .up) { action in press(.up, action) }
                Spacer()
                DPadDot(shortcut: .down) { action in press(.down, action) }
            }
            .frame(height: size)
            .padding(.vertical, 12)

            HStack {
                DPadDot(shortcut: .left) { action in press(.left, action) }
                Spacer()
                DPadDot(shortcut: .right) { action in press(.right, action) }
            }
            .frame(width: size)
            .padding(.horizontal, 12)

            Circle()
                .fill(.white.opacity(blinkOpacity))
                .frame(width: size, height: size)
                .allowsHitTesting(false)
        }
        // Swipe over the pad (trackpad / Magic Mouse) streams as a touch,
        // matching iOS. Hit testing stays off so button clicks pass through.
        .overlay(
            DPadSwipeCapture(
                isEnabled: swipeEnabled,
                onBegan: { manager.touchBegan(referenceSize: CGSize(width: size * 1.5, height: size * 1.5)) },
                onChanged: { manager.touchMoved(translation: $0) },
                onEnded: { manager.touchEnded(translation: $0, velocity: $1) }
            )
            .allowsHitTesting(false)
        )
        .onChange(of: manager.keyboardBlinkCounter) { _, _ in
            if Self.dpadButtons.contains(manager.keyboardBlinkButton) { blink() }
        }
    }
}

struct DPadDot: View {
    let shortcut: RemoteShortcut
    let action: (InputAction) -> Void

    var body: some View {
        Circle()
            .fill(Color(nsColor: DS.Colors.remoteButtonForeground))
            .frame(width: 5, height: 5)
            .frame(width: 30, height: 30)
            .overlay(RemoteButtonGesture(onInput: action))
            .shortcutHint(shortcut)
            .help(shortcut.label)
    }
}

struct RemoteCircleButton: View {
    @Environment(AppleTVManager.self) private var manager
    let imageName: String
    let button: CompanionButton
    let shortcut: RemoteShortcut
    let size: CGFloat
    let action: (InputAction) -> Void
    @State private var blinkOpacity: Double = 0

    /// Its key is being held down on the keyboard.
    private var isHeld: Bool { manager.heldButton == button }

    private func press(_ input: InputAction) {
        blink()
        action(input)
    }

    private func blink() {
        blinkOpacity = 0.25
        withAnimation(.easeOut(duration: 0.2)) { blinkOpacity = 0 }
    }

    var body: some View {
        Image(imageName)
            .resizable()
            .scaledToFit()
            .frame(width: size * 0.33, height: size * 0.33)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(nsColor: DS.Colors.remoteButton)))
            .overlay(Circle().fill(.white.opacity(blinkOpacity)).allowsHitTesting(false))
            .overlay(Circle().fill(.white.opacity(isHeld ? 0.22 : 0)).allowsHitTesting(false))
            .scaleEffect(isHeld ? 0.94 : 1)
            .animation(.easeOut(duration: 0.1), value: isHeld)
            .overlay(RemoteButtonGesture { input in press(input) })
            .shortcutHint(shortcut, alignment: .bottom, offset: CGSize(width: 0, height: -7))
            .help(shortcut.label)
            .onChange(of: manager.keyboardBlinkCounter) { _, _ in
                if manager.keyboardBlinkButton == button { blink() }
            }
    }
}

struct VolumePill: View {
    @Environment(AppleTVManager.self) private var manager
    let width: CGFloat
    let height: CGFloat
    let onUp: () -> Void
    let onDown: () -> Void
    @State private var blinkOpacity: Double = 0

    private func blink() {
        blinkOpacity = 0.25
        withAnimation(.easeOut(duration: 0.2)) { blinkOpacity = 0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: { blink(); onUp() }) {
                Image(systemName: "plus")
                    .font(.system(size: width * 0.3, weight: .medium))
                    .foregroundStyle(Color(nsColor: DS.Colors.remoteButtonForeground))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(RemoteShortcut.volumeUp.label)

            Button(action: { blink(); onDown() }) {
                Image(systemName: "minus")
                    .font(.system(size: width * 0.3, weight: .medium))
                    .foregroundStyle(Color(nsColor: DS.Colors.remoteButtonForeground))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(RemoteShortcut.volumeDown.label)
        }
        .frame(width: width, height: height)
        .background(Capsule().fill(Color(nsColor: DS.Colors.remoteButton)))
        .overlay(Capsule().fill(.white.opacity(blinkOpacity)).allowsHitTesting(false))
        .clipShape(Capsule())
        .shortcutHint(.volumeUp, alignment: .top, offset: CGSize(width: 0, height: 7))
        .shortcutHint(.volumeDown, alignment: .bottom, offset: CGSize(width: 0, height: -7))
        .onChange(of: manager.keyboardBlinkCounter) { _, _ in
            if manager.keyboardBlinkButton == .volumeUp || manager.keyboardBlinkButton == .volumeDown {
                blink()
            }
        }
    }
}

struct PowerButton: View {
    let onTap: () -> Void
    let onLongPress: () -> Void
    @State private var didLongPress = false

    init(onTap: @escaping () -> Void, onLongPress: @escaping () -> Void) {
        self.onTap = onTap
        self.onLongPress = onLongPress
    }

    var body: some View {
        Image(systemName: "power")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 24, height: 24)
            .background(Circle().fill(Color.secondary.opacity(0.12)))
            .onTapGesture {
                guard !didLongPress else {
                    didLongPress = false
                    return
                }
                onTap()
            }
            .onLongPressGesture(minimumDuration: 0.5) {
                didLongPress = true
                onLongPress()
            }
    }
}

/// Prevents `isMovableByWindowBackground` from intercepting drags on this view.
/// Place as a `.background()` on any interactive area that needs to handle its own drag gestures.
struct WindowDragBlocker: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NonDraggableView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class NonDraggableView: NSView {
    override var mouseDownCanMoveWindow: Bool { false }
}
