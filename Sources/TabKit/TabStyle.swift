import AppKit

/// Where a tab's controls sit, when they show and how big everything is. The defaults start from Xcode 27.3's measured tabs,
/// with pinned tabs first and a pin in place of their close button, and a strip uses them unless its `style` is set.
package struct TabStyle: Equatable {
  package enum Side: String, CaseIterable {
    case leading, trailing
  }

  package enum Control: String, CaseIterable {
    case close, buttons, pin
  }

  package enum Visibility: String, CaseIterable {
    case always, hover, selected, hoverOrSelected, never
  }

  package enum HoverShape: String, CaseIterable {
    case none, circle, roundedRectangle, capsule
  }

  package enum SymbolWeight: String, CaseIterable {
    case regular, medium, semibold, bold
  }

  package enum SymbolColor: String, CaseIterable {
    /// The button's own color, or the title's in a strip with `editsSelectedTab`.
    case automatic
    /// The color of the tab's title, which follows selection.
    case title
    case primary, secondary, tertiary, accent
  }

  package enum PinLayout: String, CaseIterable {
    /// A pinned tab stays where it is.
    case inPlace
    /// Pinned tabs come first.
    case leading
    /// Pinned tabs come first and show only their icons.
    case leadingCompact
  }

  /// One kind of control: the close button, the pin button or the host's `TabButton`s.
  package struct ControlStyle: Equatable {
    package var side: Side
    package var visibility = Visibility.hover
    package var symbolSize: CGFloat = 10
    package var hoverShape = HoverShape.none
  }

  package var close = ControlStyle(side: .leading, hoverShape: .circle)
  package var buttons = ControlStyle(side: .trailing, hoverShape: .circle)
  /// The pin button of a tab that isn't pinned; `pinnedVisibility` takes over once it is.
  package var pin = ControlStyle(side: .trailing, symbolSize: 9, hoverShape: .circle)
  /// The controls from a tab's end inward, for those that share a side.
  package var order: [Control] = [.close, .buttons, .pin]
  package var symbolWeight = SymbolWeight.regular
  package var symbolColor = SymbolColor.title
  /// Two points less than the room a control's slot takes from the title, which is also the width of the tab that presses a control without a hover shape.
  package var controlSize: CGFloat = 18
  /// The width of a control's hover shape, which is all of the tab that presses it.
  package var hoverSize: CGFloat = 18
  /// From one control's center to the next.
  package var controlSpacing: CGFloat = 18
  /// From the end of the selection capsule to the center of the first control.
  package var controlInset: CGFloat = 14
  /// The icon sits in the innermost leading control's slot and gives way to it on hover, like Safari's.
  package var iconSharesControlSlot = false
  package var dotSide = Side.trailing
  package var centersTitle = true

  package var height: CGFloat = 30
  /// The room above and below the track.
  package var trackInset: CGFloat = 1
  /// The room between the track and the selection capsule.
  package var selectionInset: CGFloat = 2
  /// The line between two unselected tabs; zero leaves it out.
  package var dividerHeight: CGFloat = 16
  /// An unselected tab narrower than this shows only its icon.
  package var titledMinimumWidth: CGFloat = 95
  /// How narrow centered tabs get before the row scrolls.
  package var centeredMinimumWidth: CGFloat = 150
  package var iconSize: CGFloat = 14
  package var iconSpacing: CGFloat = 4.5
  package var titleGap: CGFloat = 2
  package var edgePadding: CGFloat = 8
  package var fillsHoveredTab = false

  /// A tab that isn't pinned has a pin button too, an outline that pins it.
  package var pinsFromTab = true
  /// When a pinned tab shows its pin.
  package var pinnedVisibility = Visibility.always
  package var pinLayout = PinLayout.leading
  package var pinnedCompactWidth: CGFloat = 40
  /// Whether a pinned tab has a close button and closes on a middle click.
  package var closesPinnedTabs = false

  package init() {}

  /// The selection capsule of a tab with `frame`, which the strip's field covers while the tab is edited.
  package func selectionFrame(in frame: NSRect) -> NSRect {
    // Insets past the middle give a null rect, whose infinite origin AppKit's layout raises on. A collapsed strip has no height.
    frame.insetBy(dx: min(selectionInset, frame.width / 2), dy: min(trackInset + selectionInset, frame.height / 2))
  }

  package subscript(control: Control) -> ControlStyle {
    switch control {
    case .close: close
    case .buttons: buttons
    case .pin: pin
    }
  }
}

extension TabStyle.SymbolWeight {
  var fontWeight: NSFont.Weight {
    switch self {
    case .regular: .regular
    case .medium: .medium
    case .semibold: .semibold
    case .bold: .bold
    }
  }
}

extension TabStyle.HoverShape {
  var borderShape: NSControl.BorderShape? {
    switch self {
    case .none: nil
    case .circle: .circle
    case .roundedRectangle: .roundedRectangle
    case .capsule: .capsule
    }
  }
}

extension TabStyle.Visibility {
  /// `revealed` is the pointer over the tab or keyboard focus inside it.
  func shows(selected: Bool, revealed: Bool) -> Bool {
    switch self {
    case .always: true
    case .hover: revealed
    case .selected: selected
    case .hoverOrSelected: selected || revealed
    case .never: false
    }
  }
}
