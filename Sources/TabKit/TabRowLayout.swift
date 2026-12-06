import Foundation

struct TabRowLayout {
  let availableWidth: CGFloat
  let tabWidth: CGFloat
  let viewportWidth: CGFloat
  let documentWidth: CGFloat
  let overflowWidth: CGFloat
  /// Where the first tab starts; past zero only for a lone tab narrower than the row.
  let leadingOffset: CGFloat
  let hasLoneTab: Bool

  /// A lone tab takes `loneTabWidth` when the row is wider, centered on `loneTabCenter` as far as the row allows.
  init(availableWidth: CGFloat, tabCount: Int, minimumTabWidth: CGFloat, overflowControlWidth: CGFloat, loneTabWidth: CGFloat? = nil, loneTabCenter: CGFloat = 0) {
    let minimumWidth = minimumTabWidth * CGFloat(tabCount)
    self.availableWidth = availableWidth
    overflowWidth = minimumWidth > availableWidth ? min(availableWidth, overflowControlWidth) : 0
    viewportWidth = availableWidth - overflowWidth

    if tabCount == 1, let loneTabWidth, loneTabWidth < viewportWidth {
      hasLoneTab = true
      tabWidth = loneTabWidth
      leadingOffset = min(max(0, loneTabCenter - loneTabWidth / 2), viewportWidth - loneTabWidth)
    } else {
      hasLoneTab = false
      tabWidth = max(minimumTabWidth, viewportWidth / CGFloat(max(1, tabCount)))
      leadingOffset = 0
    }

    documentWidth = max(viewportWidth, tabWidth * CGFloat(tabCount))
  }

  func frame(at index: Int, height: CGFloat) -> CGRect {
    CGRect(x: leadingOffset + CGFloat(index) * tabWidth, y: 0, width: tabWidth, height: height)
  }

  func index(at center: CGFloat, count: Int) -> Int {
    min(max(0, Int(floor((center - leadingOffset) / tabWidth))), max(0, count - 1))
  }
}
