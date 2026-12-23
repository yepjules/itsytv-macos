import AppKit

// MARK: - Itsyhome promo banner

final class ItsyhomePromoView: HighlightingMenuItemView {

    private var isHovered = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        onMouseEnter = { [weak self] in self?.isHovered = true }
        onMouseExit = { [weak self] in self?.isHovered = false }
        setupContent()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupContent() {
        let width = bounds.width
        let height = bounds.height
        let insetX: CGFloat = 4
        let insetRect = NSRect(x: insetX, y: 0, width: width - insetX * 2, height: height)

        // Icon
        let iconSize: CGFloat = 32
        let iconX = insetRect.minX + DS.Spacing.md
        let iconY = (height - iconSize) / 2
        let iconView = NSImageView(frame: NSRect(x: iconX, y: iconY, width: iconSize, height: iconSize))
        iconView.image = Bundle.main.image(forResource: "itsyhome-icon")
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = 6
        iconView.layer?.masksToBounds = true
        addSubview(iconView)

        // Title
        let textX = iconX + iconSize + DS.Spacing.sm
        let chevronSize: CGFloat = 10
        let textMaxWidth = insetRect.maxX - textX - DS.Spacing.md - chevronSize - DS.Spacing.xs
        let titleLabel = NSTextField(labelWithString: "HomeKit in menu bar")
        titleLabel.frame = NSRect(x: textX, y: height / 2 + 1, width: textMaxWidth, height: 17)
        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        // Subtitle
        let subtitleLabel = NSTextField(labelWithString: "Try Itsyhome – it's free")
        subtitleLabel.frame = NSRect(x: textX, y: height / 2 - 16, width: textMaxWidth, height: 15)
        subtitleLabel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = NSColor.white.withAlphaComponent(0.75)
        subtitleLabel.lineBreakMode = .byTruncatingTail
        addSubview(subtitleLabel)

        // Chevron
        let chevronX = insetRect.maxX - DS.Spacing.md - chevronSize
        let chevronY = (height - chevronSize) / 2
        let chevronView = NSImageView(frame: NSRect(x: chevronX, y: chevronY, width: chevronSize, height: chevronSize))
        chevronView.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        chevronView.contentTintColor = NSColor.white.withAlphaComponent(0.75)
        chevronView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(chevronView)
    }

    override func draw(_ dirtyRect: NSRect) {
        let insetRect = bounds.insetBy(dx: 4, dy: 0)

        if isHovered {
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: insetRect, xRadius: 4, yRadius: 4).fill()
        } else {
            let gradient = NSGradient(
                starting: DS.Colors.promoGradientStart,
                ending: DS.Colors.promoGradientEnd
            )
            gradient?.draw(in: NSBezierPath(roundedRect: insetRect, xRadius: 6, yRadius: 6), angle: 0)
        }
    }
}
