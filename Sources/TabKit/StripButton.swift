import AppKit

class StripButton: NSButton {
  var onFocusChange: () -> Void = {}
  /// The symbol's color. It goes in the symbol because a toolbar draws a bordered button's content tint as the label color.
  var tint: NSColor? {
    didSet {
      if tint != oldValue { updateImage() }
    }
  }
  private(set) var hasKeyboardFocus = false
  private var symbol: String?
  private var pointSize: CGFloat = 10
  private var weight = NSFont.Weight.medium

  init(symbol: String? = nil, label: String? = nil, pointSize: CGFloat = 10) {
    super.init(frame: .zero)
    isBordered = false
    focusRingType = .default
    setButtonType(.momentaryPushIn)

    if let symbol, let label { setSymbol(symbol, label: label, pointSize: pointSize) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  func setSymbol(_ symbol: String, label: String, pointSize: CGFloat = 10, weight: NSFont.Weight = .medium) {
    self.symbol = symbol
    resizeSymbol(pointSize: pointSize, weight: weight)
    imagePosition = .imageOnly
    toolTip = label
    setAccessibilityLabel(label)
  }

  func resizeSymbol(pointSize: CGFloat, weight: NSFont.Weight) {
    (self.pointSize, self.weight) = (pointSize, weight)
    updateImage()
  }

  // A toolbar draws a bordered button's symbol at the large scale and its border at the regular size, so the scale is named here and the control size below.
  private func updateImage() {
    guard let symbol else { return }

    var configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight, scale: .medium)

    if let tint { configuration = configuration.applying(.init(hierarchicalColor: tint)) }

    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
  }

  /// The border the button shows only under the pointer.
  func setHoverShape(_ shape: TabStyle.HoverShape) {
    isBordered = shape != .none
    guard let borderShape = shape.borderShape else { return }

    bezelStyle = .accessoryBarAction
    self.borderShape = borderShape
    controlSize = .small
    showsBorderOnlyWhileMouseInside = true
  }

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

  override func menu(for event: NSEvent) -> NSMenu? { superview?.menu(for: event) }
}
