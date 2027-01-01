import AppKit

extension TabStrip {
  public var isEditing: Bool { editingID != nil }

  /// Turns the selected tab into a field holding its `fieldText`, all of it selected. Does nothing unless `editsSelectedTab` is on
  /// and the tab has a `fieldText`.
  public func beginEditing() {
    guard editsSelectedTab, let item = group.selected, let text = item.fieldText, let cell = cells[item.id] else { return }
    // A pinned tab drawn as an icon has no room for the field's text.
    guard compactCount(in: [item.id]) == 0 else { return }

    editingID = item.id
    field.stringValue = text
    // Cells added since the field joined the row would sit above it.
    row.addSubview(field, positioned: .above, relativeTo: nil)
    needsLayout = true
    layoutSubtreeIfNeeded()
    row.scrollToVisible(cell.frame)
    window?.makeFirstResponder(field)
  }

  /// Puts the tab back without submitting the field's text.
  public func endEditing() { finishEditing(submitting: false) }

  func finishEditing(submitting: Bool) {
    guard let id = editingID else { return }

    editingID = nil
    let text = field.stringValue

    if field.currentEditor() != nil { window?.makeFirstResponder(nil) }

    needsLayout = true
    onFieldChange(nil)

    if submitting { onAction(.submit(id, text: text)) }
  }
}

/// The capsule field a strip with `editsSelectedTab` shows in place of the selected tab, like Safari's. Return submits; Escape,
/// leaving the field, or the clear button on an empty field cancels.
final class TabField: NSTextField, NSTextFieldDelegate {
  static let clearWidth: CGFloat = 24

  override class var cellClass: AnyClass? {
    get { FieldCell.self }
    set {}
  }

  var onEnd: (_ submitting: Bool) -> Void = { _ in }
  var onChange: (String) -> Void = { _ in }
  let clearButton = StripButton(symbol: "xmark.circle.fill", label: String(localized: .fieldClear))

  init() {
    super.init(frame: .zero)
    isEditable = true
    isSelectable = true
    isBordered = false
    isBezeled = false
    drawsBackground = false
    focusRingType = .default
    usesSingleLineMode = true
    lineBreakMode = .byTruncatingTail
    cell?.isScrollable = true
    // Without a content type, AutoFill offers one-time codes from Messages in the empty field.
    contentType = .URL
    delegate = self

    clearButton.refusesFirstResponder = true
    clearButton.tint = .labelColor
    clearButton.target = self
    clearButton.action = #selector(clear)
    addSubview(clearButton)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  nonisolated override var mouseDownCanMoveWindow: Bool { false }

  override func layout() {
    super.layout()
    clearButton.frame = NSRect(x: 0, y: 0, width: Self.clearWidth, height: bounds.height)
  }

  @objc private func clear() {
    guard let editor = currentEditor(), !editor.string.isEmpty else { return onEnd(false) }

    editor.selectAll(nil)
    editor.delete(nil)
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    switch selector {
    case #selector(NSResponder.insertNewline(_:)): onEnd(true)
    case #selector(NSResponder.cancelOperation(_:)): onEnd(false)
    default: return false
    }

    return true
  }

  func controlTextDidChange(_ notification: Notification) { onChange(stringValue) }

  func controlTextDidEndEditing(_ notification: Notification) { onEnd(false) }

  /// Draws the capsule and its focus ring, and keeps the text clear of the clear button and vertically centered.
  final class FieldCell: NSTextFieldCell {
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
      let height = cellSize(forBounds: rect).height
      let leading = TabField.clearWidth
      return NSRect(x: rect.minX + leading, y: rect.midY - height / 2, width: max(0, rect.width - leading - rect.height / 2), height: height)
    }

    // The field editor takes the frame it's given, not the drawing rect.
    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
      super.select(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
      super.edit(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
      NSColor.textBackgroundColor.setFill()
      NSBezierPath(roundedRect: cellFrame, xRadius: cellFrame.height / 2, yRadius: cellFrame.height / 2).fill()
      drawInterior(withFrame: cellFrame, in: controlView)
    }

    override func drawFocusRingMask(withFrame cellFrame: NSRect, in controlView: NSView) {
      NSBezierPath(roundedRect: cellFrame, xRadius: cellFrame.height / 2, yRadius: cellFrame.height / 2).fill()
    }

    override func focusRingMaskBounds(forFrame cellFrame: NSRect, in controlView: NSView) -> NSRect { cellFrame }
  }
}
