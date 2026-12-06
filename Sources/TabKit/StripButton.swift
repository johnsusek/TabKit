import AppKit

class StripButton: NSButton {
  var onFocusChange: () -> Void = {}
  private(set) var hasKeyboardFocus = false

  init(symbol: String? = nil, label: String? = nil, pointSize: CGFloat = 10) {
    super.init(frame: .zero)
    isBordered = false
    focusRingType = .default
    setButtonType(.momentaryPushIn)

    if let symbol, let label { setSymbol(symbol, label: label, pointSize: pointSize) }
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
