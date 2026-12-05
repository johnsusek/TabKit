import AppKit

/// Glass that never takes clicks. Each sits in its own container, because a glass container further up, such as a toolbar's,
/// would otherwise draw the glass over the strip's labels.
final class StripGlass: NSGlassEffectContainerView {
  let glass = Glass()

  init() {
    super.init(frame: .zero)
    glass.contentView = NSView()
    contentView = glass
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    glass.frame = bounds
    glass.cornerRadius = bounds.height / 2
  }

  final class Glass: NSGlassEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}
