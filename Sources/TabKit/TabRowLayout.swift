import Foundation

/// Centered tabs, like Safari's compact tabs: each is `tabWidth` wide when there's room, the selected one at least
/// `selectedMinimumWidth`, centered on `center`.
struct CenteredTabs {
  var tabWidth: CGFloat
  var selectedMinimumWidth: CGFloat
  var center: CGFloat
}

struct TabRowLayout {
  let availableWidth: CGFloat
  let tabWidth: CGFloat
  let selectedWidth: CGFloat
  /// Where the viewport starts in the strip; past zero only for centered tabs narrower than the row.
  let viewportX: CGFloat
  let viewportWidth: CGFloat
  let documentWidth: CGFloat
  let overflowWidth: CGFloat
  let hasLoneTab: Bool
  /// The slot the selected tab is shown in, which takes `selectedWidth`.
  var selectedIndex: Int?

  init(availableWidth: CGFloat, tabCount: Int, minimumTabWidth: CGFloat, overflowControlWidth: CGFloat, centered: CenteredTabs? = nil) {
    let count = CGFloat(max(1, tabCount))
    self.availableWidth = availableWidth
    overflowWidth = minimumTabWidth * CGFloat(tabCount) > availableWidth ? min(availableWidth, overflowControlWidth) : 0
    let fitWidth = availableWidth - overflowWidth

    guard let centered, overflowWidth == 0 else {
      tabWidth = max(minimumTabWidth, fitWidth / count)
      selectedWidth = tabWidth
      viewportX = 0
      viewportWidth = fitWidth
      documentWidth = max(fitWidth, tabWidth * CGFloat(tabCount))
      hasLoneTab = false
      return
    }

    tabWidth = max(minimumTabWidth, min(centered.tabWidth, fitWidth / count))
    selectedWidth = max(tabWidth, min(centered.selectedMinimumWidth, fitWidth - tabWidth * (count - 1)))
    viewportWidth = tabWidth * (count - 1) + selectedWidth
    viewportX = min(max(0, centered.center - viewportWidth / 2), fitWidth - viewportWidth)
    documentWidth = viewportWidth
    hasLoneTab = tabCount == 1
  }

  func frame(at index: Int, height: CGFloat) -> CGRect {
    var x = CGFloat(index) * tabWidth

    if let selectedIndex, selectedIndex < index { x += selectedWidth - tabWidth }

    return CGRect(x: x, y: 0, width: index == selectedIndex ? selectedWidth : tabWidth, height: height)
  }

  /// The tab under a point in the row, clamped to the row.
  func index(at x: CGFloat, count: Int) -> Int {
    var index = Int(floor(x / tabWidth))

    if let selectedIndex, index > selectedIndex {
      let selectedEnd = frame(at: selectedIndex, height: 0).maxX
      index = x < selectedEnd ? selectedIndex : selectedIndex + 1 + Int(floor((x - selectedEnd) / tabWidth))
    }

    return min(max(0, index), max(0, count - 1))
  }

  /// The slot a dragged tab of `width` whose left edge is at `x` would drop into, with the other tabs at `tabWidth`.
  func slot(forTabAt x: CGFloat, width: CGFloat, count: Int) -> Int {
    min(max(0, Int(floor((x + width / 2 - tabWidth / 2) / tabWidth + 0.5))), max(0, count - 1))
  }
}
