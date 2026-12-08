import Foundation

/// Centered tabs, like Safari's compact tabs: each is `tabWidth` wide and the selected one at least `selectedMinimumWidth` while
/// there's room. Short of room, the selected tab takes `crowdedSelectedWidth` and the others shrink, down to their icons.
struct CenteredTabs {
  var tabWidth: CGFloat
  var selectedMinimumWidth: CGFloat
  var crowdedSelectedWidth: CGFloat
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
    let others = count - 1
    let minimumWidth = tabCount == 0 ? 0 : minimumTabWidth * others + (centered?.crowdedSelectedWidth ?? minimumTabWidth)
    self.availableWidth = availableWidth
    hasLoneTab = centered != nil && tabCount == 1
    overflowWidth = !hasLoneTab && minimumWidth > availableWidth ? min(availableWidth, overflowControlWidth) : 0
    let fitWidth = availableWidth - overflowWidth

    guard let centered else {
      tabWidth = max(minimumTabWidth, fitWidth / count)
      selectedWidth = tabWidth
      viewportX = 0
      viewportWidth = fitWidth
      documentWidth = max(fitWidth, tabWidth * CGFloat(tabCount))
      return
    }

    let roomySelectedWidth = max(centered.tabWidth, centered.selectedMinimumWidth)

    if hasLoneTab {
      selectedWidth = min(roomySelectedWidth, fitWidth)
      tabWidth = selectedWidth
    } else if overflowWidth > 0 {
      selectedWidth = centered.crowdedSelectedWidth
      tabWidth = minimumTabWidth
    } else if centered.tabWidth * others + roomySelectedWidth <= fitWidth {
      selectedWidth = roomySelectedWidth
      tabWidth = centered.tabWidth
    } else {
      selectedWidth = min(max(fitWidth / count, centered.crowdedSelectedWidth), fitWidth - minimumTabWidth * others)
      tabWidth = min(centered.tabWidth, (fitWidth - selectedWidth) / others)
    }

    documentWidth = tabWidth * others + selectedWidth
    viewportWidth = min(fitWidth, documentWidth)
    viewportX = min(max(0, centered.center - viewportWidth / 2), fitWidth - viewportWidth)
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
