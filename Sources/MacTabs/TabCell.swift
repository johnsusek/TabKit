import AppKit

@MainActor
final class TabCell: NSView {
  private static let controlSpace: CGFloat = 24

  var onMiddleClick: () -> Void = {}

  let titleButton = StripButton()
  let titleIcon = NSImageView()
  let titleLabel = NSTextField(labelWithString: "")
  let closeButton = StripButton(symbol: "xmark", label: String(localized: "Close Tab", bundle: .module))
  let pinButton = StripButton()

  private let selectionGlass = SelectionGlass()
  private let divider = NSBox()
  private let titleStack = NSStackView()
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

    titleStack.orientation = .horizontal
    titleStack.alignment = .centerY
    titleStack.distribution = .fill
    titleStack.spacing = 6
    titleStack.translatesAutoresizingMaskIntoConstraints = false
    titleStack.addArrangedSubview(titleIcon)
    titleStack.addArrangedSubview(titleLabel)
    titleIcon.setContentCompressionResistancePriority(.required, for: .horizontal)
    titleLabel.lineBreakMode = .byTruncatingMiddle
    titleLabel.maximumNumberOfLines = 1
    titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    addSubview(titleStack)

    titleButton.title = ""
    titleButton.setAccessibilityRole(.radioButton)
    titleButton.translatesAutoresizingMaskIntoConstraints = false

    for button in [titleButton, closeButton, pinButton] {
      button.onFocusChange = { [weak self] in self?.updateAppearance() }
      addSubview(button)
    }

    NSLayoutConstraint.activate([
      titleButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.controlSpace),
      titleButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.controlSpace),
      titleButton.topAnchor.constraint(equalTo: topAnchor),
      titleButton.bottomAnchor.constraint(equalTo: bottomAnchor),
      titleStack.centerXAnchor.constraint(equalTo: titleButton.centerXAnchor),
      titleStack.centerYAnchor.constraint(equalTo: titleButton.centerYAnchor),
      titleStack.widthAnchor.constraint(lessThanOrEqualTo: titleButton.widthAnchor)
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override func accessibilityChildren() -> [Any]? {
    [titleButton, closeButton, pinButton].filter { !$0.isHidden }
  }

  func apply(_ item: TabItem, selected: Bool, active: Bool) {
    self.item = item
    self.selected = selected
    isWindowActive = active
    titleButton.toolTip = item.title
    titleButton.setAccessibilityLabel(item.title)
    titleButton.setAccessibilitySelected(selected)
    titleLabel.stringValue = item.title
    titleIcon.image = item.symbol.flatMap {
      NSImage(systemSymbolName: $0, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
    }
    titleIcon.image?.isTemplate = true
    titleIcon.isHidden = titleIcon.image == nil

    let isPinned = item.kind == .pinned
    pinButton.setSymbol(isPinned ? "pin.fill" : "pin", label: isPinned ? String(localized: "Unpin Tab", bundle: .module) : String(localized: "Pin Tab", bundle: .module), pointSize: 9)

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

    titleIcon.contentTintColor = foreground
    titleLabel.textColor = foreground
    titleLabel.font = font
    pinButton.contentTintColor = isWindowActive ? nil : foreground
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

  func setSymbol(_ symbol: String, label: String, pointSize: CGFloat = 10) {
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: pointSize, weight: .medium))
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
