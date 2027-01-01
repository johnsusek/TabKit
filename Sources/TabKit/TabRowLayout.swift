import Foundation

/// Centered tabs, like Safari's compact tabs: each is `tabWidth` wide and the selected one at least `selectedMinimumWidth` while
/// there's room. Short of room, the selected tab takes `crowdedSelectedWidth` and the others shrink to the row's minimum.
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
  /// The first tabs of the row, which are pinned and drawn as icons `compactWidth` wide.
  let compactCount: Int
  let compactWidth: CGFloat
  /// The slot the selected tab is shown in, which takes `selectedWidth` unless it is a compact one.
  var selectedIndex: Int?

  private var compactTotal: CGFloat { CGFloat(compactCount) * compactWidth }

  init(availableWidth: CGFloat, tabCount: Int, minimumTabWidth: CGFloat, overflowControlWidth: CGFloat, centered: CenteredTabs? = nil, compactCount: Int = 0, compactWidth: CGFloat = 0, selectedIsCompact: Bool = false) {
    var centered = centered

    // With a compact tab selected, none of the others is the wide one.
    if selectedIsCompact, let tabs = centered {
      centered?.selectedMinimumWidth = tabs.tabWidth
      centered?.crowdedSelectedWidth = minimumTabWidth
    }

    self.compactCount = min(compactCount, tabCount)
    self.compactWidth = compactWidth
    let compactTotal = CGFloat(self.compactCount) * compactWidth
    let wideCount = tabCount - self.compactCount
    let count = CGFloat(max(1, wideCount))
    let others = count - 1
    let minimumWidth = compactTotal + (wideCount == 0 ? 0 : minimumTabWidth * others + (centered?.crowdedSelectedWidth ?? minimumTabWidth))
    self.availableWidth = availableWidth
    hasLoneTab = centered != nil && tabCount == 1
    overflowWidth = !hasLoneTab && minimumWidth > availableWidth ? min(availableWidth, overflowControlWidth) : 0
    let rowWidth = availableWidth - overflowWidth
    let fitWidth = max(0, rowWidth - compactTotal)

    guard let centered else {
      tabWidth = max(minimumTabWidth, fitWidth / count)
      selectedWidth = tabWidth
      viewportX = 0
      viewportWidth = rowWidth
      documentWidth = max(rowWidth, compactTotal + tabWidth * CGFloat(wideCount))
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
      tabWidth = others == 0 ? selectedWidth : min(centered.tabWidth, (fitWidth - selectedWidth) / others)
    }

    // An empty strip keeps the selected tab's room, so the new tab button stays where it sits beside a lone tab.
    documentWidth = compactTotal + (wideCount == 0 && tabCount > 0 ? 0 : tabWidth * others + selectedWidth)
    viewportWidth = min(rowWidth, documentWidth)
    viewportX = min(max(0, centered.center - viewportWidth / 2), rowWidth - viewportWidth)
  }

  func frame(at index: Int, height: CGFloat) -> CGRect {
    guard index >= compactCount else { return CGRect(x: CGFloat(index) * compactWidth, y: 0, width: compactWidth, height: height) }

    var x = compactTotal + CGFloat(index - compactCount) * tabWidth

    if let selectedIndex, selectedIndex >= compactCount, selectedIndex < index { x += selectedWidth - tabWidth }

    return CGRect(x: x, y: 0, width: index == selectedIndex ? selectedWidth : tabWidth, height: height)
  }

  /// The tab under a point in the row, clamped to the row.
  func index(at x: CGFloat, count: Int) -> Int {
    let last = max(0, count - 1)

    if compactCount > 0, x < compactTotal { return min(max(0, Int(floor(x / compactWidth))), last) }

    // A strip with no room past its icons has tabs of no width.
    guard tabWidth > 0 else { return last }

    var index = compactCount + Int(floor((x - compactTotal) / tabWidth))

    if let selectedIndex, selectedIndex >= compactCount, index > selectedIndex {
      let selectedEnd = frame(at: selectedIndex, height: 0).maxX
      index = x < selectedEnd ? selectedIndex : selectedIndex + 1 + Int(floor((x - selectedEnd) / tabWidth))
    }

    return min(max(0, index), last)
  }

  /// The slot a dragged tab of `width` whose left edge is at `x` would drop into, with the other tabs at `tabWidth`.
  func slot(forTabAt x: CGFloat, width: CGFloat, count: Int) -> Int {
    let center = x + width / 2
    let last = max(0, count - 1)

    if compactCount > 0, center < compactTotal { return min(max(0, Int(floor(center / compactWidth))), last) }

    guard tabWidth > 0 else { return last }

    return min(max(0, compactCount + Int(floor((center - compactTotal - tabWidth / 2) / tabWidth + 0.5))), last)
  }
}
