import AppKit

@MainActor
final class TabCell: NSView {
  let titleButton = StripButton()
  let closeButton = StripButton(symbol: "xmark", label: String(localized: "Close Tab", bundle: .module))
  let pinButton = StripButton(symbol: "pin", label: String(localized: "Pin Tab", bundle: .module))

  private var item: TabItem?
  private var selected = false
  private var isHovered = false
  private var tracking: NSTrackingArea?

  var isWindowActive = false {
    didSet {
      if oldValue != isWindowActive { updateAppearance() }
    }
  }

  init() {
    super.init(frame: .zero)
    titleButton.setAccessibilityRole(.radioButton)
    titleButton.alignment = .left
    titleButton.lineBreakMode = .byTruncatingMiddle
    titleButton.imagePosition = .imageLeading
    addSubview(titleButton)
    addSubview(closeButton)
    addSubview(pinButton)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override var intrinsicContentSize: NSSize {
    let width = min(220, max(100, titleButton.intrinsicContentSize.width + 50))
    return NSSize(width: width, height: TabStrip.height)
  }

  func apply(_ item: TabItem, selected: Bool, active: Bool) {
    self.item = item
    self.selected = selected
    isWindowActive = active
    titleButton.toolTip = item.title
    titleButton.setAccessibilityLabel(item.title)
    titleButton.setAccessibilitySelected(selected)
    titleButton.image = item.symbol.flatMap {
      NSImage(systemSymbolName: $0, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
    }

    let isPinned = item.kind == .pinned
    pinButton.setSymbol(isPinned ? "pin.fill" : "pin", label: isPinned ? String(localized: "Unpin Tab", bundle: .module) : String(localized: "Pin Tab", bundle: .module))

    switch item.kind {
    case .regular: titleButton.setAccessibilityHelp(nil)
    case .preview: titleButton.setAccessibilityHelp(String(localized: "Preview", bundle: .module))
    case .pinned: titleButton.setAccessibilityHelp(String(localized: "Pinned", bundle: .module))
    }

    updateAppearance()
    invalidateIntrinsicContentSize()
  }

  override func layout() {
    super.layout()
    closeButton.frame = NSRect(x: 2, y: 0, width: 22, height: bounds.height)
    pinButton.frame = NSRect(x: bounds.width - 24, y: 0, width: 22, height: bounds.height)
    titleButton.frame = NSRect(x: 24, y: 0, width: max(0, bounds.width - 48), height: bounds.height)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()

    if let tracking { removeTrackingArea(tracking) }

    let tracking = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
    addTrackingArea(tracking)
    self.tracking = tracking
  }

  override func mouseEntered(with event: NSEvent) {
    isHovered = true
    updateAppearance()
  }

  override func mouseExited(with event: NSEvent) {
    isHovered = false
    updateAppearance()
  }

  override func menu(for event: NSEvent) -> NSMenu? { titleButton.menuProvider?() }

  override func mouseDown(with event: NSEvent) { titleButton.mouseDown(with: event) }

  override func draw(_ dirtyRect: NSRect) {
    guard selected || isHovered && isWindowActive else { return }

    (selected ? NSColor.secondarySystemFill : NSColor.tertiarySystemFill).setFill()
    bounds.insetBy(dx: 0, dy: 2).fill()

    if selected {
      (isWindowActive ? NSColor.controlAccentColor : NSColor.separatorColor).setFill()
      NSRect(x: 3, y: 1, width: bounds.width - 6, height: 2).fill()
    }
  }

  private func updateAppearance() {
    guard let item else { return }

    var font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)

    if item.kind == .preview {
      font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
    }

    let active = selected && isWindowActive
    titleButton.attributedTitle = NSAttributedString(
      string: item.title,
      attributes: [.font: font, .foregroundColor: active ? NSColor.labelColor : NSColor.secondaryLabelColor]
    )
    let showsControls = isHovered && isWindowActive || selected && isWindowActive
    closeButton.isHidden = !showsControls
    pinButton.isHidden = !showsControls && item.kind != .pinned
    needsDisplay = true
  }
}

@MainActor
final class StripButton: NSButton {
  var onPress: () -> Void = {}
  var onDrag: ((NSEvent) -> Void)?
  var onKey: ((NSEvent) -> Bool)?
  var menuProvider: (() -> NSMenu?)?

  init(symbol: String? = nil, label: String? = nil) {
    super.init(frame: .zero)
    isBordered = false
    focusRingType = .default
    setButtonType(.momentaryPushIn)
    target = self
    action = #selector(pressed)

    if let symbol, let label { setSymbol(symbol, label: label) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  func setSymbol(_ symbol: String, label: String) {
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: 10, weight: .medium))
    imagePosition = .imageOnly
    toolTip = label
    setAccessibilityLabel(label)
  }

  @objc private func pressed() { onPress() }

  override func keyDown(with event: NSEvent) {
    if onKey?(event) == true { return }

    super.keyDown(with: event)
  }

  override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() ?? super.menu(for: event) }

  override func mouseDown(with event: NSEvent) {
    guard let onDrag, let window else { return super.mouseDown(with: event) }

    let start = event.locationInWindow
    highlight(true)
    defer { highlight(false) }

    while let next = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let point = next.locationInWindow

      if next.type == .leftMouseUp {
        if let parent = superview, parent.bounds.contains(parent.convert(point, from: nil)) { onPress() }
        return
      }

      if abs(point.x - start.x) >= 4 || abs(point.y - start.y) >= 4 {
        onDrag(next)
        return
      }
    }
  }
}
