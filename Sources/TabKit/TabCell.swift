import AppKit

final class TabCell: StripButton {
  /// Fits the close button, one tab button and the pin side by side.
  static let minimumWidth: CGFloat = 68
  static let dotSize = NSImage.SymbolConfiguration(pointSize: 7, weight: .regular)
  static let dotImage = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(dotSize)

  let id: String
  let titleIcon = NSImageView()
  let titleLabel = NSTextField(labelWithString: "")
  let closeButton = StripButton(symbol: "xmark", label: String(localized: .tabClose))
  /// An outline that pins the tab, or a filled pin that unpins it.
  let pinButton = StripButton(symbol: "pin", label: String(localized: .tabPin), pointSize: 9)
  private(set) var buttons: [StripButton] = []
  /// Marks activity in the accent color, or unsaved changes in gray, which win when a tab has both.
  let dot = NSImageView()

  private weak var strip: TabStrip?
  private let selectionGlass = StripGlass()
  private let hoverFill = NSBox()
  private let divider = NSBox()
  private let titleStack = NSStackView()
  private var item: TabItem?
  private var middleButtonIsDown = false
  private var titleLeading: NSLayoutConstraint!
  private var titleTrailing: NSLayoutConstraint!
  private var titleCenter: NSLayoutConstraint!
  /// Holds the title at the leading controls when the style doesn't center it.
  private var titleStart: NSLayoutConstraint!
  private var style = TabStyle()
  /// Where the title starts with no controls showing, which it keeps when they appear.
  private var restingTitleMinX: CGFloat?
  /// The pointer or keyboard focus is showing a control that is hidden at rest.
  private var revealsControl = false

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
      // The controls a tab shows at rest, which the title and dot keep clear of, can depend on the selection.
      needsLayout = true
    }
  }

  private var isPinnedCompact: Bool { style.pinLayout == .leadingCompact && item?.isPinned == true }
  /// Safari drops an unselected tab's title below a width and shows only its icon.
  private var isCompact: Bool { isPinnedCompact || (!selected && bounds.width < style.titledMinimumWidth) }
  private var hasClose: Bool { style.close.visibility != .never && (style.closesPinnedTabs || item?.isPinned != true) }
  /// The pin of a pinned tab without a close button takes the close button's slot.
  private var pinReplacesClose: Bool { item?.isPinned == true && !hasClose }
  private var hasDot: Bool { item?.hasActivity == true || item?.isEdited == true }

  /// The one control an icon-only tab shows, in place of its icon.
  private var compactControl: StripButton? {
    if hasClose { return closeButton }

    return item?.isPinned == true && visibility(of: .pin) != .never ? pinButton : nil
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

    hoverFill.boxType = .custom
    hoverFill.borderWidth = 0
    hoverFill.fillColor = .quaternarySystemFill
    hoverFill.isHidden = true
    hoverFill.setAccessibilityElement(false)
    addSubview(hoverFill)
    selectionGlass.isHidden = true
    addSubview(selectionGlass)

    divider.boxType = .separator
    divider.isHidden = true
    divider.setAccessibilityElement(false)
    addSubview(divider)

    titleStack.orientation = .horizontal
    titleStack.alignment = .centerY
    titleStack.distribution = .fill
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
    closeButton.toolTip = strip?.closeToolTip ?? closeButton.toolTip
    pinButton.target = self
    pinButton.action = #selector(pinPressed)
    applyStyle()

    for button in [self, closeButton, pinButton] {
      button.onFocusChange = { [weak self] in self?.updateAppearance() }
    }

    dot.image = Self.dotImage
    dot.imageScaling = .scaleNone
    dot.setAccessibilityElement(false)
    addSubview(dot)
    addSubview(closeButton)
    addSubview(pinButton)

    titleLeading = titleStack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: style.controlSpacing)
    titleTrailing = titleStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -style.controlSpacing)
    // A new cell starts at width zero, where required bounds would conflict with the stack's own spacing.
    titleLeading.priority = .init(999)
    titleTrailing.priority = .init(999)
    // Centering gives way to the title's width, so a long title slides off center to fill the space between the controls, like Safari's.
    titleCenter = titleStack.centerXAnchor.constraint(equalTo: centerXAnchor)
    titleCenter.priority = .init(200)
    titleStart = titleStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: style.controlSpacing)
    titleStart.priority = .init(200)

    NSLayoutConstraint.activate([titleCenter, titleStack.centerYAnchor.constraint(equalTo: centerYAnchor), titleLeading, titleTrailing])
  }

  override class var cellClass: AnyClass? {
    get { ButtonCell.self }
    set {}
  }

  /// A button's accessibility element is its cell, so the tab's visible controls are the cell's children. As the button's own children they would sit beside the cell, which made each tab its own child without end.
  private final class ButtonCell: NSButtonCell {
    override func accessibilityChildren() -> [Any]? {
      guard let tab = controlView as? TabCell else { return nil }

      return (tab.controls(on: .leading) + tab.controls(on: .trailing).reversed()).map(\.button).filter { !$0.isHidden }.compactMap(\.cell)
    }
  }

  func apply(_ item: TabItem, selected: Bool, active: Bool) {
    let iconChanged = self.item == nil || self.item?.icon != item.icon
    let buttonsChanged = self.item?.buttons != item.buttons

    let pinChanged = self.item?.isPinned != item.isPinned

    // The pin, the dot and a pinned tab's missing close button change the room the title has.
    if pinChanged || hasDot != (item.hasActivity || item.isEdited) { needsLayout = true }

    self.item = item

    if pinChanged { updatePinSymbol() }

    if iconChanged { updateIcon() }
    if buttonsChanged { makeButtons(item.buttons) }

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

  /// The controls this tab has on a side, from its end inward. Each keeps its slot whether or not it shows.
  private func controls(on side: TabStyle.Side) -> [(button: StripButton, control: TabStyle.Control)] {
    var slots: [(StripButton, TabStyle.Control)] = []
    let order = pinReplacesClose ? style.order.filter { $0 != .pin }.map { $0 == .close ? .pin : $0 } : style.order

    for control in order where self.side(of: control) == side && visibility(of: control) != .never {
      switch control {
      case .close:
        if hasClose { slots.append((closeButton, control)) }
      case .pin:
        if item?.isPinned == true || style.pinsFromTab { slots.append((pinButton, control)) }
      case .buttons: slots += buttons.map { ($0, control) }
      }
    }

    return slots
  }

  private func side(of control: TabStyle.Control) -> TabStyle.Side { control == .pin && pinReplacesClose ? style.close.side : style[control].side }

  /// A pinned tab's pin follows its own rule.
  private func visibility(of control: TabStyle.Control) -> TabStyle.Visibility {
    control == .pin && item?.isPinned == true ? style.pinnedVisibility : style[control].visibility
  }

  private func showsAtRest(_ control: TabStyle.Control) -> Bool { visibility(of: control).shows(selected: selected, revealed: false) }

  private func updatePinSymbol() {
    let pinned = item?.isPinned == true
    pinButton.setSymbol(pinned ? "pin.fill" : "pin", label: String(localized: pinned ? .tabUnpin : .tabPin), pointSize: style.pin.symbolSize, weight: style.symbolWeight.fontWeight)
  }

  override func layout() {
    super.layout()
    let glass = style.selectionFrame(in: bounds)
    selectionGlass.frame = glass
    hoverFill.frame = glass
    hoverFill.cornerRadius = glass.height / 2
    divider.frame = NSRect(x: 0, y: (bounds.height - style.dividerHeight) / 2, width: 1, height: style.dividerHeight)
    let leading = controls(on: .leading)
    let trailing = controls(on: .trailing)
    let compact = isCompact
    let center = compact ? compactControl : nil
    // A control without a hover shape takes presses over the tab's whole height.
    let slotWidth = style.controlSize + 2

    for (side, slots) in [(TabStyle.Side.leading, leading), (.trailing, trailing)] {
      for (index, slot) in slots.enumerated() {
        // The one other control an icon-only tab can show is its pin, which takes the slot at the tab's end.
        let centerX = slot.button === center ? bounds.midX : slotCenter(compact ? 0 : index, on: side, in: glass)

        if style[slot.control].hoverShape == .none {
          slot.button.frame = NSRect(x: centerX - slotWidth / 2, y: 0, width: slotWidth, height: bounds.height)
        } else {
          slot.button.frame = NSRect(x: centerX - style.hoverSize / 2, y: (bounds.height - style.hoverSize) / 2, width: style.hoverSize, height: style.hoverSize)
        }
      }
    }

    // The dot takes the first slot on its side that is empty at rest, and hides when the pointer fills it.
    let dotSlots = style.dotSide == .leading ? leading : trailing
    let dotIndex = compact ? 0 : dotSlots.firstIndex { !showsAtRest($0.control) } ?? dotSlots.count
    dot.frame = NSRect(x: slotCenter(dotIndex, on: style.dotSide, in: glass) - slotWidth / 2, y: 0, width: slotWidth, height: bounds.height)

    // A pinned icon-only tab has no slot to spare, so its dot sits above the icon's trailing corner.
    if compact && item?.isPinned == true {
      let iconEnd = bounds.midX + (titleIcon.image?.size.width ?? 0) / 2
      dot.frame = NSRect(x: min(iconEnd, glass.maxX - 9), y: bounds.midY - 10, width: 9, height: 9)
    }

    // Leading controls always hold their room. Trailing ones take it from the title only while they show.
    var leadingSlots = leading.count
    var trailingSlots = compact ? 0 : (trailing.lastIndex { !$0.button.isHidden } ?? -1) + 1

    if hasDot && !compact {
      if style.dotSide == .leading { leadingSlots = max(leadingSlots, dotIndex + 1) } else { trailingSlots = max(trailingSlots, dotIndex + 1) }
    }

    var leadingInset = glass.minX + style.edgePadding

    if leadingSlots > 0 {
      let innermost = slotCenter(leadingSlots - 1, on: .leading, in: glass)
      let dotLeads = hasDot && style.dotSide == .leading
      let sharesSlot = style.iconSharesControlSlot && !dotLeads && !showsAtRest(leading[leadingSlots - 1].control)
      leadingInset = innermost + slotWidth / 2 + style.titleGap

      if sharesSlot, let icon = titleIcon.image { leadingInset = innermost - icon.size.width / 2 }
    }

    var trailingInset = -(bounds.maxX - glass.maxX + style.edgePadding)

    if trailingSlots > 0 { trailingInset = -(bounds.maxX - slotCenter(trailingSlots - 1, on: .trailing, in: glass) + slotWidth / 2 + style.titleGap) }

    titleStart.constant = leadingInset

    // Controls appearing at the trailing end truncate the title rather than sliding it left.
    if revealsControl, let restingTitleMinX { leadingInset = max(leadingInset, restingTitleMinX) }

    if titleLeading.constant != leadingInset || titleTrailing.constant != trailingInset {
      titleLeading.constant = leadingInset
      titleTrailing.constant = trailingInset
      super.layout()
    }

    if !revealsControl && !compact { restingTitleMinX = titleStack.frame.minX }

    if compact != titleLabel.isHidden { updateAppearance() }

    updateIconYield()
  }

  private func slotCenter(_ index: Int, on side: TabStyle.Side, in glass: NSRect) -> CGFloat {
    let offset = style.controlInset + style.controlSpacing * CGFloat(index)
    return side == .leading ? glass.minX + offset : glass.maxX - offset
  }

  /// Fades a title icon that a showing leading control covers; a short centered title keeps its icon.
  private func updateIconYield() {
    let covered = controls(on: .leading).contains { !$0.button.isHidden && titleStack.frame.minX < $0.button.frame.maxX }
    titleIcon.alphaValue = covered && !isCompact ? 0 : 1
  }

  private func updateIcon() {
    switch item?.icon {
    case .symbol(let name):
      titleIcon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: style.iconSize - 3, weight: .regular))
      titleIcon.image?.isTemplate = true
    case .image(let image):
      let scale = min(1, style.iconSize / max(image.size.width, image.size.height, 1))
      titleIcon.image = image.copy() as? NSImage
      titleIcon.image?.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
    case nil: titleIcon.image = nil
    }

    // The title's leading inset depends on whether there is an icon.
    needsLayout = true
  }

  private func makeButtons(_ items: [TabButton]) {
    buttons.forEach { $0.removeFromSuperview() }
    buttons = items.map { item in
      let button = StripButton(symbol: item.symbol, label: item.label)
      button.resizeSymbol(pointSize: style.buttons.symbolSize, weight: style.symbolWeight.fontWeight)
      button.setHoverShape(style.buttons.hoverShape)
      button.toolTip = item.toolTip ?? item.label
      button.identifier = NSUserInterfaceItemIdentifier(item.id)
      button.target = self
      button.action = #selector(buttonPressed)
      button.onFocusChange = { [weak self] in self?.updateAppearance() }
      button.isHidden = true
      addSubview(button)
      return button
    }
    needsLayout = true
  }

  private func applyStyle() {
    let weight = style.symbolWeight.fontWeight
    closeButton.resizeSymbol(pointSize: style.close.symbolSize, weight: weight)
    closeButton.setHoverShape(style.close.hoverShape)
    updatePinSymbol()
    pinButton.setHoverShape(style.pin.hoverShape)

    for button in buttons {
      button.resizeSymbol(pointSize: style.buttons.symbolSize, weight: weight)
      button.setHoverShape(style.buttons.hoverShape)
    }

    titleStack.spacing = style.iconSpacing
    restingTitleMinX = nil
    updateIcon()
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

    guard startedHere, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }

    if style.closesPinnedTabs || item?.isPinned != true { strip?.requestClose(id, withPointer: true) }
  }

  @objc private func pressed() {
    guard let strip else { return }
    guard strip.editsSelectedTab, strip.group.selection == id, item?.fieldText != nil else { return strip.onAction(.select(id)) }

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
    let showsTitle = icon == nil || !isPinnedCompact
    let iconWidth = icon.map { $0.size.width + (showsTitle ? titleStack.spacing : 0) } ?? 0
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    let title = NSAttributedString(string: titleLabel.stringValue, attributes: [.font: titleFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: style])
    let titleSize = title.size()
    let titleWidth = showsTitle ? min(ceil(titleSize.width), bounds.width - 2 * padding - iconWidth) : 0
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

      if showsTitle { title.draw(with: NSRect(x: padding + iconWidth, y: (rect.height - titleSize.height) / 2, width: titleWidth, height: titleSize.height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]) }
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
    let newStyle = strip?.resolvedStyle ?? style

    if newStyle != style {
      style = newStyle
      applyStyle()
    }

    // An inactive window dims the controls whatever color the style names.
    var controlTint: NSColor?
    var pinTint: NSColor?

    switch style.symbolColor {
    case _ where !isWindowActive: (controlTint, pinTint) = (foreground, foreground)
    case .automatic: controlTint = strip?.editsSelectedTab == true ? foreground : nil
    case .title: (controlTint, pinTint) = (foreground, foreground)
    case .primary: (controlTint, pinTint) = (.labelColor, .labelColor)
    case .secondary: (controlTint, pinTint) = (.secondaryLabelColor, .secondaryLabelColor)
    case .tertiary: (controlTint, pinTint) = (.tertiaryLabelColor, .tertiaryLabelColor)
    case .accent: (controlTint, pinTint) = (.controlAccentColor, .controlAccentColor)
    }

    closeButton.tint = controlTint
    pinButton.tint = pinTint
    let hasFocus = ([self, closeButton, pinButton] + buttons).contains { $0.hasKeyboardFocus }
    let revealed = isWindowActive && (isHovered || hasFocus)
    let compact = isCompact
    let center = compact ? compactControl : nil
    var showing: [StripButton] = []
    revealsControl = false

    for (button, control) in controls(on: .leading) + controls(on: .trailing) {
      var shows = visibility(of: control).shows(selected: selected, revealed: revealed)
      var atRest = showsAtRest(control)

      // An icon-only tab shows its icon at rest and one control under the pointer. A pinned tab that is only too narrow for its title keeps its pin.
      if button === center {
        shows = revealed
        atRest = false
      } else if compact && (control != .pin || isPinnedCompact || !item.isPinned) {
        shows = false
      }

      if shows { showing.append(button) }
      if shows && !atRest { revealsControl = true }
    }

    // Keyboard focus on a control that is about to hide, such as the close button of a tab being pinned, moves to the close or pin button, or the tab without either, before it drops to the window. The move updates the tab again.
    if let window, let focused = ([closeButton, pinButton] + buttons).first(where: \.hasKeyboardFocus), !showing.contains(where: { $0 === focused }) {
      window.makeFirstResponder([closeButton, pinButton].first { button in showing.contains { $0 === button } } ?? self)
      return
    }

    // Hiding the first responder moves keyboard focus, so a button is hidden only when its state changes.
    for button in [closeButton, pinButton] + buttons {
      let hidden = !showing.contains { $0 === button }

      if button.isHidden != hidden {
        button.isHidden = hidden
        needsLayout = true
      }
    }

    for button in buttons { button.tint = controlTint }

    let showsDot = hasDot && !revealsControl

    if dot.isHidden == showsDot {
      dot.isHidden = !showsDot
      needsLayout = true
    }

    dot.contentTintColor = item.isEdited ? .secondaryLabelColor : .controlAccentColor
    // An icon-only tab keeps room for its icon and one control only.
    titleLabel.isHidden = compact
    titleIcon.isHidden = titleIcon.image == nil || (compact && center?.isHidden == false)
    titleLeading.isActive = !compact
    titleTrailing.isActive = !compact
    titleStart.isActive = !compact && !style.centersTitle
    titleCenter.isActive = compact || style.centersTitle
    selectionGlass.isHidden = !selected
    hoverFill.isHidden = !style.fillsHoveredTab || !isHovered || selected || !isWindowActive
    updateIconYield()
  }
}
