import AppKit

final class TabCell: StripButton {
  private static let controlSpace: CGFloat = 24
  private static let iconSize: CGFloat = 14
  private static let titleGap: CGFloat = 2
  private static let edgePadding: CGFloat = 8
  /// Safari drops an unselected tab's title below about this width and shows only its icon.
  private static let titledMinimumWidth: CGFloat = 95
  /// The close button's hover circle, as wide as Safari's, which is all of the tab that closes it. The rest of an icon-only tab selects it.
  private static let closeSize: CGFloat = 20
  static let minimumWidth = 2 * controlSpace
  static let dotSize = NSImage.SymbolConfiguration(pointSize: 7, weight: .regular)
  static let dotImage = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(dotSize)

  let id: String
  let titleIcon = NSImageView()
  let titleLabel = NSTextField(labelWithString: "")
  let closeButton = StripButton(symbol: "xmark", label: String(localized: .tabClose))
  /// Shows left of the tab buttons on a hovered pinned tab.
  let pinButton = StripButton(symbol: "pin.fill", label: String(localized: .tabUnpin), pointSize: 9)
  private(set) var buttons: [StripButton] = []
  /// Marks activity in the accent color, or unsaved changes in gray, which win when a tab has both.
  let dot = NSImageView()

  private weak var strip: TabStrip?
  private let selectionGlass = StripGlass()
  private let divider = NSBox()
  private let titleStack = NSStackView()
  private var item: TabItem?
  private var middleButtonIsDown = false
  private var titleLeading: NSLayoutConstraint!
  private var titleTrailing: NSLayoutConstraint!
  /// The title's point size while the strip edits its selected tab, which sizes the controls like Safari's; nil sizes them like Xcode's.
  private var safariSymbolSize: CGFloat?
  /// Where the title starts with no controls showing, which it keeps when they appear.
  private var restingTitleMinX: CGFloat?
  /// How many control slots at the trailing end are showing, which is all the room the title gives up there.
  private var trailingSlots = 0 {
    didSet {
      if oldValue != trailingSlots { needsLayout = true }
    }
  }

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

  private var isCompact: Bool { !selected && bounds.width < Self.titledMinimumWidth }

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

    selectionGlass.isHidden = true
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
    titleLabel.lineBreakMode = .byTruncatingTail
    titleLabel.maximumNumberOfLines = 1
    titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    addSubview(titleStack)

    closeButton.target = self
    closeButton.action = #selector(closePressed)
    closeButton.isBordered = true
    closeButton.bezelStyle = .accessoryBarAction
    closeButton.borderShape = .circle
    closeButton.showsBorderOnlyWhileMouseInside = true
    closeButton.toolTip = strip?.closeToolTip ?? closeButton.toolTip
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

    titleLeading = titleStack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: Self.controlSpace)
    titleTrailing = titleStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Self.controlSpace)
    // A new cell starts at width zero, where required bounds would conflict with the stack's own spacing.
    titleLeading.priority = .init(999)
    titleTrailing.priority = .init(999)
    // Centering gives way to the title's width, so a long title slides off center to fill the space between the controls, like Safari's.
    let titleCenter = titleStack.centerXAnchor.constraint(equalTo: centerXAnchor)
    titleCenter.priority = .init(200)

    NSLayoutConstraint.activate([titleCenter, titleStack.centerYAnchor.constraint(equalTo: centerYAnchor), titleLeading, titleTrailing])
  }

  static func glassFrame(in frame: NSRect) -> NSRect { frame.insetBy(dx: 2, dy: TabStrip.trackVerticalInset + 2) }

  override class var cellClass: AnyClass? {
    get { ButtonCell.self }
    set {}
  }

  /// A button's accessibility element is its cell, so the tab's visible controls are the cell's children. As the button's own children they would sit beside the cell, which made each tab its own child without end.
  private final class ButtonCell: NSButtonCell {
    override func accessibilityChildren() -> [Any]? {
      guard let tab = controlView as? TabCell else { return nil }

      return ([tab.closeButton, tab.pinButton] + tab.buttons.reversed()).filter { !$0.isHidden }.compactMap(\.cell)
    }
  }

  func apply(_ item: TabItem, selected: Bool, active: Bool) {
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

      // The title's leading inset depends on whether there is an icon.
      needsLayout = true
    }

    if self.item?.buttons != item.buttons { makeButtons(item.buttons) }

    self.item = item
    self.selected = selected
    isWindowActive = active
    toolTip = item.toolTip ?? item.title
    setAccessibilityLabel(item.title)
    titleLabel.stringValue = item.title

    var help: [String] = []

    if item.hasActivity { help.append(String(localized: .tabActivity)) }
    if item.isEdited { help.append(String(localized: .tabEdited)) }
    if item.isPinned { help.append(String(localized: .tabPinned)) }

    setAccessibilityHelp(help.isEmpty ? nil : ListFormatter.localizedString(byJoining: help))
    updateAppearance()
  }

  override func layout() {
    super.layout()
    selectionGlass.frame = Self.glassFrame(in: bounds)
    divider.frame = NSRect(x: 0, y: bounds.height / 4, width: 1, height: bounds.height / 2)
    // Safari centers its controls a point inside its capsule's end caps and spaces them 20pt apart.
    let inset = safariSymbolSize == nil ? 11 : selectionGlass.frame.height / 2 + 1
    let spacing = safariSymbolSize == nil ? Self.controlSpace : 20
    let leadingSlot = NSRect(x: selectionGlass.frame.minX + inset - 11, y: 0, width: 22, height: bounds.height)
    // A hovered icon-only tab shows its close button in place of the icon, like Safari's.
    let closeCenter = isCompact ? bounds.midX : leadingSlot.midX
    closeButton.frame = NSRect(x: closeCenter - Self.closeSize / 2, y: (bounds.height - Self.closeSize) / 2, width: Self.closeSize, height: Self.closeSize)
    let trailingSlot = NSRect(x: selectionGlass.frame.maxX - inset - 11, y: 0, width: 22, height: bounds.height)
    // The icon sits in the close button's slot and gives way to it on hover, like Safari's.
    var leadingInset = leadingSlot.maxX + Self.titleGap

    if let icon = titleIcon.image { leadingInset = leadingSlot.midX - icon.size.width / 2 }

    dot.frame = trailingSlot
    pinButton.frame = trailingSlot.offsetBy(dx: -spacing * CGFloat(buttons.count), dy: 0)

    for (index, button) in buttons.enumerated() {
      button.frame = trailingSlot.offsetBy(dx: -spacing * CGFloat(index), dy: 0)
    }

    var trailingInset = -(bounds.maxX - selectionGlass.frame.maxX + Self.edgePadding)

    if trailingSlots > 0 { trailingInset = -(bounds.maxX - trailingSlot.minX + spacing * CGFloat(trailingSlots - 1) + Self.titleGap) }

    let resting = ([closeButton, pinButton] + buttons).allSatisfy(\.isHidden)

    // Controls appearing at the trailing end truncate the title rather than sliding it left.
    if !resting, let restingTitleMinX { leadingInset = max(leadingInset, restingTitleMinX) }

    if titleLeading.constant != leadingInset || titleTrailing.constant != trailingInset {
      titleLeading.constant = leadingInset
      titleTrailing.constant = trailingInset
      super.layout()
    }

    if resting && !isCompact { restingTitleMinX = titleStack.frame.minX }

    if isCompact != titleLabel.isHidden { updateAppearance() }

    updateIconYield()
  }

  /// Fades a title icon that shares the leading slot with a showing close button; a short centered title keeps its icon.
  private func updateIconYield() {
    titleIcon.alphaValue = !closeButton.isHidden && !isCompact && titleStack.frame.minX < closeButton.frame.maxX ? 0 : 1
  }

  private func makeButtons(_ items: [TabButton]) {
    buttons.forEach { $0.removeFromSuperview() }
    buttons = items.map { item in
      let button = StripButton(symbol: item.symbol, label: item.label, pointSize: safariSymbolSize ?? 10)
      button.toolTip = item.toolTip ?? item.label
      button.identifier = NSUserInterfaceItemIdentifier(item.id)
      button.target = self
      button.action = #selector(buttonPressed)
      button.onFocusChange = { [weak self] in self?.updateAppearance() }
      addSubview(button)
      return button
    }
    needsLayout = true
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }

    return hit === closeButton || hit === pinButton || buttons.contains { $0 === hit } ? hit : self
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

        return pressed()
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

  @objc private func pressed() {
    guard let strip else { return }
    guard strip.editsSelectedTab, strip.group.selection == id else { return strip.onAction(.select(id)) }

    strip.beginEditing()
  }

  @objc private func closePressed() { strip?.requestClose(id, withPointer: window?.currentEvent?.type == .leftMouseUp) }

  @objc private func pinPressed() { strip?.onAction(.togglePin(id)) }

  @objc private func buttonPressed(_ sender: StripButton) {
    if let button = sender.identifier?.rawValue { strip?.onAction(.button(id, id: button)) }
  }

  /// The compact capsule that follows the pointer once the tab is dragged out of the strip.
  func dragImage() -> NSImage {
    let padding: CGFloat = 8
    let icon = titleIcon.image
    let iconWidth = icon.map { $0.size.width + titleStack.spacing } ?? 0
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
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
    let font = strip?.titleFont ?? .systemFont(ofSize: NSFont.smallSystemFontSize)
    return item?.isPreview == true ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
  }

  func updateAppearance() {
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
    let safariSize = strip?.editsSelectedTab == true ? titleFont.pointSize : nil

    if safariSize != safariSymbolSize {
      safariSymbolSize = safariSize
      closeButton.setSymbol(safariSize == nil ? "xmark" : "xmark.circle.fill", label: String(localized: .tabClose), pointSize: safariSize.map { $0 - 1 } ?? 10)

      for (button, tab) in zip(buttons, item.buttons) { button.setSymbol(tab.symbol, label: tab.label, pointSize: safariSize ?? 10) }

      needsLayout = true
    }

    let controlTint = safariSize == nil ? nil : foreground
    closeButton.contentTintColor = controlTint
    // Unpinning hides the pin, so keyboard focus moves to the close button before it drops to the window.
    if !item.isPinned && pinButton.hasKeyboardFocus { window?.makeFirstResponder(closeButton) }

    let hasFocus = ([self, closeButton, pinButton] + buttons).contains { $0.hasKeyboardFocus }
    let showsControls = isWindowActive && (isHovered || hasFocus)
    closeButton.isHidden = !showsControls
    dot.isHidden = showsControls || !(item.hasActivity || item.isEdited)
    dot.contentTintColor = item.isEdited ? .secondaryLabelColor : .controlAccentColor
    // An icon-only tab keeps room for its icon and close button only.
    titleLabel.isHidden = isCompact
    titleIcon.isHidden = titleIcon.image == nil || (isCompact && showsControls)
    titleLeading.isActive = !isCompact
    titleTrailing.isActive = !isCompact
    pinButton.isHidden = !item.isPinned || !showsControls

    for button in buttons {
      button.isHidden = isCompact || !showsControls
      button.contentTintColor = controlTint
    }

    selectionGlass.isHidden = !selected

    if isCompact {
      trailingSlots = 0
    } else if showsControls {
      // Keeps the dot's slot while hovered, so the title holds still.
      trailingSlots = max(buttons.count + (item.isPinned ? 1 : 0), item.hasActivity || item.isEdited ? 1 : 0)
    } else {
      trailingSlots = dot.isHidden ? 0 : 1
    }

    updateIconYield()
  }
}
