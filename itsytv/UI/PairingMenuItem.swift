import AppKit
import ItsytvCore

// MARK: - Pairing menu item

final class PairingMenuItem: NSMenuItem {

    private let manager: AppleTVManager
    private var digits: [Int?] = [nil, nil, nil, nil]
    private var digitLabels: [NSTextField] = []
    private var digitBoxes: [NSView] = []
    private weak var containerView: PairingContainerView?
    private weak var titleLabel: NSTextField?
    private weak var spinner: NSProgressIndicator?
    private var isSubmitted = false

    init(manager: AppleTVManager) {
        self.manager = manager
        super.init(title: "Pairing", action: nil, keyEquivalent: "")
        self.view = buildView()
    }

    required init(coder: NSCoder) {
        fatalError()
    }

    private var currentIndex: Int {
        digits.firstIndex(where: { $0 == nil }) ?? 4
    }

    private func buildView() -> NSView {
        let width = DS.ControlSize.menuItemWidth
        let padding = DS.Spacing.lg

        // Layout
        let digitBoxSize: CGFloat = 44
        let digitBoxSpacing: CGFloat = DS.Spacing.sm
        let allDigitsWidth = digitBoxSize * 4 + digitBoxSpacing * 3
        let titleHeight: CGFloat = 17
        let closeButtonSize: CGFloat = 20
        let topPadding = DS.Spacing.md
        let afterTitle = DS.Spacing.md
        let bottomPadding = DS.Spacing.lg

        let totalHeight = topPadding + titleHeight + afterTitle + digitBoxSize + bottomPadding

        let container = PairingContainerView(
            frame: NSRect(x: 0, y: 0, width: width, height: totalHeight),
            onDigit: { [weak self] digit in self?.enterDigit(digit) },
            onBackspace: { [weak self] in self?.backspace() },
            onCancel: { [weak self] in self?.manager.disconnect() }
        )
        containerView = container

        // Title
        let titleY = totalHeight - topPadding - titleHeight
        let title = NSTextField(labelWithString: "Enter PIN from your Apple TV")
        title.frame = NSRect(x: padding, y: titleY, width: width - padding * 2 - closeButtonSize - DS.Spacing.sm, height: titleHeight)
        title.font = DS.Typography.labelMedium
        title.textColor = DS.Colors.foreground
        container.addSubview(title)
        titleLabel = title

        // Close (X) button — top right
        let closeX = width - padding - closeButtonSize
        let closeY = titleY + (titleHeight - closeButtonSize) / 2
        let closeButton = PairingCloseButton(frame: NSRect(x: closeX, y: closeY, width: closeButtonSize, height: closeButtonSize))
        closeButton.onPress = { [weak self] in
            self?.manager.disconnect()
        }
        container.addSubview(closeButton)

        // Digit boxes — centered
        let digitsY = titleY - afterTitle - digitBoxSize
        let digitsX = (width - allDigitsWidth) / 2
        let digitBoxBg = NSColor(name: nil) { $0.isDark ? NSColor(white: 0.22, alpha: 1) : NSColor(white: 0.82, alpha: 1) }
        let digitBoxBorder = NSColor(name: nil) { $0.isDark ? NSColor(white: 0.40, alpha: 1) : NSColor(white: 0.60, alpha: 1) }
        let digitBoxFocusBorder = NSColor(name: nil) { $0.isDark ? NSColor(white: 0.70, alpha: 1) : NSColor(white: 0.30, alpha: 1) }

        for i in 0..<4 {
            let boxX = digitsX + CGFloat(i) * (digitBoxSize + digitBoxSpacing)
            let box = DigitBoxView(frame: NSRect(x: boxX, y: digitsY, width: digitBoxSize, height: digitBoxSize))
            box.bgColor = digitBoxBg
            box.borderColor = digitBoxBorder
            box.focusBorderColor = digitBoxFocusBorder
            container.addSubview(box)
            digitBoxes.append(box)

            let labelHeight: CGFloat = 22
            let labelY = (digitBoxSize - labelHeight) / 2
            let label = NSTextField(labelWithString: "")
            label.frame = NSRect(x: 0, y: labelY, width: digitBoxSize, height: labelHeight)
            label.font = NSFont.monospacedDigitSystemFont(ofSize: 18, weight: .semibold)
            label.textColor = DS.Colors.foreground
            label.alignment = .center
            box.addSubview(label)
            digitLabels.append(label)
        }

        let spinnerSize: CGFloat = 24
        let spinner = NSProgressIndicator(frame: NSRect(
            x: (width - spinnerSize) / 2,
            y: digitsY + (digitBoxSize - spinnerSize) / 2,
            width: spinnerSize,
            height: spinnerSize
        ))
        spinner.style = .spinning
        spinner.isDisplayedWhenStopped = false
        container.addSubview(spinner)
        self.spinner = spinner

        updateDigitDisplay()
        return container
    }

    func enterDigit(_ digit: Int) {
        guard !isSubmitted, currentIndex < 4 else { return }
        digits[currentIndex] = digit
        updateDigitDisplay()
        if currentIndex == 4 {
            isSubmitted = true
            showSubmitted()
            let pin = digits.compactMap { $0 }.map(String.init).joined()
            manager.submitPIN(pin)
        }
    }

    /// Lock the PIN while the Apple TV verifies it, which can take a while.
    private func showSubmitted() {
        titleLabel?.stringValue = "Pairing with Apple TV…"
        digitBoxes.forEach { $0.alphaValue = 0.3 }
        spinner?.startAnimation(nil)
    }

    func backspace() {
        let idx = currentIndex - 1
        guard !isSubmitted, idx >= 0 else { return }
        digits[idx] = nil
        updateDigitDisplay()
    }

    private func updateDigitDisplay() {
        for (i, label) in digitLabels.enumerated() {
            label.stringValue = digits[i].map(String.init) ?? ""
        }
        for (i, box) in digitBoxes.enumerated() {
            if let digitBox = box as? DigitBoxView {
                digitBox.isFocused = i == currentIndex
                digitBox.needsDisplay = true
            }
        }
    }
}

// MARK: - Digit box

private final class DigitBoxView: NSView {

    var bgColor: NSColor = .gray
    var borderColor: NSColor = .darkGray
    var focusBorderColor: NSColor = .black
    var isFocused = false

    override func draw(_ dirtyRect: NSRect) {
        bgColor.setFill()
        let path = NSBezierPath(roundedRect: bounds, xRadius: DS.Radius.md, yRadius: DS.Radius.md)
        path.fill()

        let strokeColor = isFocused ? focusBorderColor : borderColor
        strokeColor.setStroke()
        let strokePath = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: DS.Radius.md, yRadius: DS.Radius.md)
        strokePath.lineWidth = 2
        strokePath.stroke()
    }
}

// MARK: - Pairing container (captures keyboard)

private final class PairingContainerView: NSView {

    var onDigit: ((Int) -> Void)?
    var onBackspace: (() -> Void)?
    var onCancel: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    init(
        frame: NSRect,
        onDigit: @escaping (Int) -> Void,
        onBackspace: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onDigit = onDigit
        self.onBackspace = onBackspace
        self.onCancel = onCancel
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            DispatchQueue.main.async { [weak self] in
                self?.window?.makeFirstResponder(self)
            }
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 || event.characters == "\u{1B}" {
            enclosingMenuItem?.menu?.cancelTracking()
            onCancel?()
            return
        }
        guard let chars = event.characters else { return }
        for ch in chars {
            if let digit = ch.wholeNumberValue {
                onDigit?(digit)
            } else if ch == "\u{7F}" || ch == "\u{08}" {
                onBackspace?()
            }
        }
    }
}

// MARK: - Close button (X)

private final class PairingCloseButton: NSView {

    var onPress: (() -> Void)?
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            enclosingMenuItem?.menu?.cancelTracking()
            onPress?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        // Circle background
        let circleBg: NSColor = isHovered
            ? DS.Colors.muted
            : DS.Colors.secondary
        circleBg.setFill()
        NSBezierPath(ovalIn: bounds).fill()

        // X mark
        let inset: CGFloat = 6
        let path = NSBezierPath()
        path.move(to: NSPoint(x: inset, y: inset))
        path.line(to: NSPoint(x: bounds.width - inset, y: bounds.height - inset))
        path.move(to: NSPoint(x: bounds.width - inset, y: inset))
        path.line(to: NSPoint(x: inset, y: bounds.height - inset))
        path.lineWidth = 1.5
        path.lineCapStyle = .round
        DS.Colors.mutedForeground.setStroke()
        path.stroke()
    }
}
