import AppKit
import Observation
import TabKit

/// The tab settings every demo window shares, edited in the inspector.
@Observable final class Playground {
  /// Nil while the strips use the default style.
  var style: TabStyle? { didSet { apply() } }
  var minimumTabWidth: CGFloat { didSet { apply() } }
  var selectedTabMinimumWidth: CGFloat { didSet { apply() } }
  /// Counts changes to a strip's own layout, such as its tabs moving to the toolbar and centering, so the inspector reads it again.
  var revision = 0

  @ObservationIgnored private let strips = NSHashTable<TabStrip>.weakObjects()
  @ObservationIgnored private let defaults = TabStrip()

  init() {
    minimumTabWidth = defaults.minimumTabWidth
    selectedTabMinimumWidth = defaults.selectedTabMinimumWidth
  }

  var isCustom: Bool { style != nil || minimumTabWidth != defaults.minimumTabWidth || selectedTabMinimumWidth != defaults.selectedTabMinimumWidth }

  func attach(_ strip: TabStrip) {
    strips.add(strip)
    apply()
  }

  func reset() {
    style = nil
    minimumTabWidth = defaults.minimumTabWidth
    selectedTabMinimumWidth = defaults.selectedTabMinimumWidth
  }

  /// Puts every setting that differs from the default on the clipboard, one `name: value` per line.
  func copySettings(comparedTo strip: TabStrip) {
    var lines = ["editsSelectedTab: \(strip.editsSelectedTab)", "titleFont: \(strip.titleFont.pointSize)"]

    if let style { lines += differences(style, TabStyle()) }
    if minimumTabWidth != defaults.minimumTabWidth { lines.append("minimumTabWidth: \(minimumTabWidth)") }
    if selectedTabMinimumWidth != defaults.selectedTabMinimumWidth { lines.append("selectedTabMinimumWidth: \(selectedTabMinimumWidth)") }

    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
  }

  private func apply() {
    for strip in strips.allObjects {
      strip.style = style
      strip.minimumTabWidth = minimumTabWidth
      strip.selectedTabMinimumWidth = selectedTabMinimumWidth
    }
  }

  private func differences(_ value: Any, _ base: Any, prefix: String = "") -> [String] {
    var lines: [String] = []

    for (changed, original) in zip(Mirror(reflecting: value).children, Mirror(reflecting: base).children) {
      guard let label = changed.label else { continue }

      if changed.value is TabStyle.ControlStyle {
        lines += differences(changed.value, original.value, prefix: "\(label).")
        continue
      }

      let text = describe(changed.value)

      if text != describe(original.value) { lines.append("\(prefix)\(label): \(text)") }
    }

    return lines
  }

  private func describe(_ value: Any) -> String {
    guard let order = value as? [TabStyle.Control] else { return String(describing: value) }

    return order.map(\.rawValue).joined(separator: ", ")
  }
}
