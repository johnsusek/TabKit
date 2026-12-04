import AppKit

@MainActor
final class TabCell: NSView {
  var onMiddleClick: () -> Void = {}

  let titleButton = StripButton()
  let closeButton = StripButton(symbol: "xmark", label: String(localized: "Close Tab", bundle: .module))
  let pinButton = StripButton(symbol: "pin", label: String(localized: "Pin Tab", bundle: .module))

  private let selectionGlass = SelectionGlass()
  private let divider = NSBox()
  private var item: TabItem?
  private var selected = false
  private var isHovered = false
  private var middleButtonIsDown = false
  private var tracking: NSTrackingArea?

  var showsLeadingDivider: Bool {
    get { !divider.isHidden }
    set { divider.isHidden = !newValue }
  }

  var isWindowActive = false {
    didSet {
      if oldValue != isWindowActive { updateAppearance() }
    }
  }

  init() {
    super.init(frame: .zero)

    selectionGlass.contentView = NSView()
    selectionGlass.isHidden = true
    selectionGlass.setAccessibilityElement(false)
    addSubview(selectionGlass)

    divider.boxType = .separator
    divider.isHidden = true
    divider.setAccessibilityElement(false)
    addSubview(divider)

    titleButton.setAccessibilityRole(.radioButton)
    titleButton.alignment = .center
    titleButton.lineBreakMode = .byTruncatingMiddle
    titleButton.imagePosition = .imageLeading
    titleButton.imageHugsTitle = true
    for button in [titleButton, closeButton, pinButton] {
      button.onFocusChange = { [weak self] in self?.updateAppearance() }
      addSubview(button)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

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
    titleButton.image?.isTemplate = true

    let isPinned = item.kind == .pinned
    pinButton.setSymbol(isPinned ? "pin.fill" : "pin", label: isPinned ? String(localized: "Unpin Tab", bundle: .module) : String(localized: "Pin Tab", bundle: .module))

    switch item.kind {
    case .regular: titleButton.setAccessibilityHelp(nil)
    case .preview: titleButton.setAccessibilityHelp(String(localized: "Preview", bundle: .module))
    case .pinned: titleButton.setAccessibilityHelp(String(localized: "Pinned", bundle: .module))
    }

    updateAppearance()
  }

  override func layout() {
    super.layout()
    selectionGlass.frame = bounds.insetBy(dx: 2, dy: TabStrip.trackVerticalInset + 2)
    selectionGlass.cornerRadius = selectionGlass.frame.height / 2
    divider.frame = NSRect(x: 0, y: bounds.height / 4, width: 1, height: bounds.height / 2)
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

  override func mouseEntered(with event: NSEvent) { updateHover(true) }

  override func mouseExited(with event: NSEvent) { updateHover(false) }

  func updateHover(_ hovered: Bool) {
    guard isHovered != hovered else { return }

    isHovered = hovered
    updateAppearance()
  }

  override func menu(for event: NSEvent) -> NSMenu? { titleButton.menuProvider?() }

  override func mouseDown(with event: NSEvent) { titleButton.mouseDown(with: event) }

  override func otherMouseDown(with event: NSEvent) {
    guard event.buttonNumber == Int(CGMouseButton.center.rawValue) else { return super.otherMouseDown(with: event) }

    middleButtonIsDown = bounds.contains(convert(event.locationInWindow, from: nil))
  }

  override func otherMouseUp(with event: NSEvent) {
    guard event.buttonNumber == Int(CGMouseButton.center.rawValue) else { return super.otherMouseUp(with: event) }

    let startedHere = middleButtonIsDown
    middleButtonIsDown = false

    if startedHere, bounds.contains(convert(event.locationInWindow, from: nil)) { onMiddleClick() }
  }

  private func updateAppearance() {
    guard let item else { return }

    var font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: selected && isWindowActive ? .medium : .regular)

    if item.kind == .preview {
      font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
    }

    let foreground: NSColor

    switch (isWindowActive, selected) {
    case (true, true): foreground = .labelColor
    case (true, false): foreground = .secondaryLabelColor
    case (false, true): foreground = .tertiaryLabelColor
    case (false, false): foreground = .quaternaryLabelColor
    }

    titleButton.contentTintColor = foreground
    pinButton.contentTintColor = isWindowActive ? nil : foreground
    titleButton.attributedTitle = NSAttributedString(
      string: item.title,
      attributes: [.font: font, .foregroundColor: foreground]
    )
    let hasFocus = titleButton.hasKeyboardFocus || closeButton.hasKeyboardFocus || pinButton.hasKeyboardFocus
    let showsControls = isWindowActive && (isHovered || hasFocus)
    closeButton.isHidden = !showsControls
    pinButton.isHidden = !showsControls && item.kind != .pinned
    selectionGlass.isHidden = !selected
  }

  private final class SelectionGlass: NSGlassEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}

@MainActor
final class StripButton: NSButton {
  var onPress: () -> Void = {}
  var onDrag: ((NSEvent, NSPoint) -> Void)?
  var onFocusChange: () -> Void = {}
  private(set) var hasKeyboardFocus = false
  private(set) var isTrackingMouse = false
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

  override func becomeFirstResponder() -> Bool {
    guard super.becomeFirstResponder() else { return false }

    hasKeyboardFocus = true
    onFocusChange()
    return true
  }

  override func resignFirstResponder() -> Bool {
    guard super.resignFirstResponder() else { return false }

    hasKeyboardFocus = false
    onFocusChange()
    return true
  }

  override func keyDown(with event: NSEvent) {
    if onKey?(event) == true { return }

    super.keyDown(with: event)
  }

  override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() ?? super.menu(for: event) }

  override func mouseDown(with event: NSEvent) {
    isTrackingMouse = true
    defer { isTrackingMouse = false }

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
        onDrag(next, start)
        return
      }
    }
  }
}
