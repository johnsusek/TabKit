import AppKit

final class TabCell: StripButton {
  private static let controlSpace: CGFloat = 24
  private static let iconSize: CGFloat = 14
  static let minimumWidth = 2 * controlSpace
  static let dotSize = NSImage.SymbolConfiguration(pointSize: 7, weight: .regular)
  static let dotImage = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(dotSize)

  let id: String
  let titleIcon = NSImageView()
  let titleLabel = NSTextField(labelWithString: "")
  let closeButton = StripButton(symbol: "xmark", label: String(localized: .tabClose))
  let pinButton = StripButton()
  /// Marks activity in the accent color, or unsaved changes in the title's color.
  let dot = NSImageView()

  private weak var strip: TabStrip?
  private let selectionGlass = SelectionGlass()
  private let divider = NSBox()
  private let titleStack = NSStackView()
  private var item: TabItem?
  private var isPreview = false
  private var middleButtonIsDown = false

  var showsLeadingDivider: Bool {
    get { !divider.isHidden }
    set { divider.isHidden = !newValue }
  }

  var isWindowActive = false {
    didSet {
      if oldValue != isWindowActive { updateAppearance() }
    }
  }

  var selected = false {
    didSet {
      guard oldValue != selected else { return }

      setAccessibilitySelected(selected)
      updateAppearance()
    }
  }

  var isHovered = false {
    didSet {
      if oldValue != isHovered { updateAppearance() }
    }
  }

  init(id: String, strip: TabStrip? = nil) {
    self.id = id
    self.strip = strip
    super.init()
    title = ""
    target = self
    action = #selector(pressed)
    setAccessibilityRole(.radioButton)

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
    titleStack.spacing = 4.5
    titleStack.translatesAutoresizingMaskIntoConstraints = false
    titleStack.addArrangedSubview(titleIcon)
    titleStack.addArrangedSubview(titleLabel)
    titleIcon.setContentCompressionResistancePriority(.required, for: .horizontal)
    titleLabel.lineBreakMode = .byTruncatingMiddle
    titleLabel.maximumNumberOfLines = 1
    titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    addSubview(titleStack)

    closeButton.target = self
    closeButton.action = #selector(closePressed)
    pinButton.target = self
    pinButton.action = #selector(pinPressed)

    for button in [self, closeButton, pinButton] {
      button.onFocusChange = { [weak self] in self?.updateAppearance() }
    }

    dot.image = Self.dotImage
    dot.imageScaling = .scaleNone
    dot.setAccessibilityElement(false)
    addSubview(dot)
    addSubview(closeButton)
    addSubview(pinButton)

    NSLayoutConstraint.activate([
      titleStack.centerXAnchor.constraint(equalTo: centerXAnchor),
      titleStack.centerYAnchor.constraint(equalTo: centerYAnchor),
      titleStack.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -2 * Self.controlSpace)
    ])
  }

  override func accessibilityChildren() -> [Any]? {
    (super.accessibilityChildren() ?? []) + [closeButton, pinButton].filter { !$0.isHidden }
  }

  func apply(_ item: TabItem, isPreview: Bool, selected: Bool, active: Bool) {
    if self.item == nil || self.item?.icon != item.icon {
      switch item.icon {
      case .symbol(let name):
        titleIcon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
          .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        titleIcon.image?.isTemplate = true
      case .image(let image):
        let scale = min(1, Self.iconSize / max(image.size.width, image.size.height, 1))
        titleIcon.image = image.copy() as? NSImage
        titleIcon.image?.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
      case nil: titleIcon.image = nil
      }

      titleIcon.isHidden = titleIcon.image == nil
    }

    self.item = item
    self.isPreview = isPreview
    self.selected = selected
    isWindowActive = active
    toolTip = item.toolTip ?? item.title
    setAccessibilityLabel(item.title)
    titleLabel.stringValue = item.title
    pinButton.setSymbol(item.isPinned ? "pin.fill" : "pin", label: String(localized: item.isPinned ? .tabUnpin : .tabPin), pointSize: 9)

    var help: [String] = []

    if item.hasActivity { help.append(String(localized: .tabActivity)) }
    if item.isEdited { help.append(String(localized: .tabEdited)) }
    if item.isPinned { help.append(String(localized: .tabPinned)) } else if isPreview { help.append(String(localized: .tabPreview)) }

    setAccessibilityHelp(help.isEmpty ? nil : ListFormatter.localizedString(byJoining: help))
    updateAppearance()
  }

  override func layout() {
    super.layout()
    selectionGlass.frame = bounds.insetBy(dx: 2, dy: TabStrip.trackVerticalInset + 2)
    selectionGlass.cornerRadius = selectionGlass.frame.height / 2
    divider.frame = NSRect(x: 0, y: bounds.height / 4, width: 1, height: bounds.height / 2)
    closeButton.frame = NSRect(x: 2, y: 0, width: 22, height: bounds.height)
    dot.frame = closeButton.frame
    pinButton.frame = NSRect(x: bounds.width - 24, y: 0, width: 22, height: bounds.height)
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }

    return hit === closeButton || hit === pinButton ? hit : self
  }

  override func menu(for event: NSEvent) -> NSMenu? { strip?.contextMenu(for: id) }

  override func keyDown(with event: NSEvent) {
    if strip?.handleKey(event, for: id) == true { return }

    super.keyDown(with: event)
  }

  override func mouseDown(with event: NSEvent) {
    guard let window else { return }

    let start = event.locationInWindow

    while let next = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      let point = next.locationInWindow

      if next.type == .leftMouseUp {
        guard bounds.contains(convert(point, from: nil)) else { return }

        pressed()

        if next.clickCount == 2 && isPreview { strip?.onAction(.promote(id)) }

        return
      }

      guard abs(point.x - start.x) < 4, abs(point.y - start.y) < 4 else {
        strip?.beginReorder(of: self, grabbedAt: start, with: next)
        return
      }
    }
  }

  // NSClickGestureRecognizer with buttonMask 0x4 also fires for buttons 3 and up, so the middle button is tracked by hand.
  override func otherMouseDown(with event: NSEvent) {
    guard event.buttonNumber == Int(CGMouseButton.center.rawValue) else { return super.otherMouseDown(with: event) }

    middleButtonIsDown = bounds.contains(convert(event.locationInWindow, from: nil))
  }

  override func otherMouseUp(with event: NSEvent) {
    guard event.buttonNumber == Int(CGMouseButton.center.rawValue) else { return super.otherMouseUp(with: event) }

    let startedHere = middleButtonIsDown
    middleButtonIsDown = false

    if startedHere, bounds.contains(convert(event.locationInWindow, from: nil)) { strip?.requestClose(id, withPointer: true) }
  }

  @objc private func pressed() { strip?.onAction(.select(id)) }

  @objc private func closePressed() { strip?.requestClose(id, withPointer: window?.currentEvent?.type == .leftMouseUp) }

  @objc private func pinPressed() { strip?.onAction(.togglePin(id)) }

  /// The compact capsule that follows the pointer once the tab is dragged out of the strip.
  func dragImage() -> NSImage {
    let padding: CGFloat = 8
    let icon = titleIcon.image
    let iconWidth = icon.map { $0.size.width + titleStack.spacing } ?? 0
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingMiddle
    let title = NSAttributedString(string: titleLabel.stringValue, attributes: [.font: titleFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: style])
    let titleSize = title.size()
    let titleWidth = min(ceil(titleSize.width), bounds.width - 2 * padding - iconWidth)
    let rect = NSRect(x: 0, y: 0, width: 2 * padding + iconWidth + titleWidth, height: selectionGlass.frame.height)
    let image = NSImage(size: rect.size)
    guard let bitmap = bitmapImageRepForCachingDisplay(in: rect), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return image }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.clear(rect)

    effectiveAppearance.performAsCurrentDrawingAppearance {
      NSColor.windowBackgroundColor.setFill()
      NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()

      if let icon {
        let iconRect = NSRect(x: padding, y: (rect.height - icon.size.height) / 2, width: icon.size.width, height: icon.size.height)
        context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
        icon.draw(in: iconRect)

        if icon.isTemplate {
          NSColor.labelColor.setFill()
          iconRect.fill(using: .sourceIn)
        }

        context.cgContext.endTransparencyLayer()
      }

      title.draw(with: NSRect(x: padding + iconWidth, y: (rect.height - titleSize.height) / 2, width: titleWidth, height: titleSize.height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    NSGraphicsContext.restoreGraphicsState()
    image.addRepresentation(bitmap)
    return image
  }

  private var titleFont: NSFont {
    let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    return isPreview ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
  }

  private func updateAppearance() {
    guard let item else { return }

    let foreground: NSColor

    switch (isWindowActive, selected) {
    case (true, true): foreground = .labelColor
    case (true, false): foreground = .secondaryLabelColor
    case (false, true): foreground = .tertiaryLabelColor
    case (false, false): foreground = .quaternaryLabelColor
    }

    titleIcon.contentTintColor = foreground
    titleLabel.textColor = foreground
    titleLabel.font = titleFont
    pinButton.contentTintColor = isWindowActive ? nil : foreground
    let hasFocus = hasKeyboardFocus || closeButton.hasKeyboardFocus || pinButton.hasKeyboardFocus
    let showsControls = isWindowActive && (isHovered || hasFocus)
    closeButton.isHidden = !showsControls
    dot.isHidden = showsControls || !(item.hasActivity || item.isEdited)
    dot.contentTintColor = item.hasActivity ? .controlAccentColor : foreground
    pinButton.isHidden = !showsControls && !item.isPinned
    selectionGlass.isHidden = !selected
  }

  private final class SelectionGlass: NSGlassEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}
