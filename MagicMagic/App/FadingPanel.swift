import AppKit

/// A panel that can go mostly see-through until the pointer is over it.
final class FadingPanel: NSPanel {
    static let fadedAlpha: CGFloat = 0.15

    var isFaded = false {
        didSet { if isFaded != oldValue { updateAlpha() } }
    }

    private var isHovered = false
    private var hoverArea: NSTrackingArea?

    /// Alpha the panel is at, or animating to.
    var targetAlpha: CGFloat { isFaded && !isHovered ? Self.fadedAlpha : 1 }

    /// Call once the content view is set. Covers the whole window, title bar included.
    func trackHover() {
        guard hoverArea == nil, let frameView = contentView?.superview else { return }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        frameView.addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return super.mouseEntered(with: event) }
        setHovered(true)
    }

    override func mouseExited(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return super.mouseExited(with: event) }
        setHovered(false)
    }

    /// No exit event arrives when the panel is hidden under the pointer.
    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        setHovered(false)
    }

    func setHovered(_ hovered: Bool) {
        guard hovered != isHovered else { return }
        isHovered = hovered
        updateAlpha()
    }

    private func updateAlpha() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            animator().alphaValue = targetAlpha
        }
    }
}
