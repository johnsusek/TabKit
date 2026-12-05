import Foundation

struct TabRowLayout {
  let availableWidth: CGFloat
  let tabWidth: CGFloat
  let viewportWidth: CGFloat
  let documentWidth: CGFloat
  let overflowWidth: CGFloat

  init(availableWidth: CGFloat, tabCount: Int, minimumTabWidth: CGFloat, overflowControlWidth: CGFloat) {
    let minimumWidth = minimumTabWidth * CGFloat(tabCount)
    self.availableWidth = availableWidth
    overflowWidth = minimumWidth > availableWidth ? min(availableWidth, overflowControlWidth) : 0
    viewportWidth = availableWidth - overflowWidth
    tabWidth = max(minimumTabWidth, viewportWidth / CGFloat(max(1, tabCount)))
    documentWidth = max(viewportWidth, tabWidth * CGFloat(tabCount))
  }

  func frame(at index: Int, height: CGFloat) -> CGRect {
    CGRect(x: CGFloat(index) * tabWidth, y: 0, width: tabWidth, height: height)
  }

  func index(at center: CGFloat, count: Int) -> Int {
    min(max(0, Int(floor(center / tabWidth))), max(0, count - 1))
  }
}
