import Foundation
import TabKit

extension TabStyle.Side {
  var title: LocalizedStringResource {
    switch self {
    case .leading: .inspectorSideLeading
    case .trailing: .inspectorSideTrailing
    }
  }
}

extension TabStyle.Control {
  var title: LocalizedStringResource {
    switch self {
    case .close: .inspectorSectionClose
    case .buttons: .inspectorSectionReload
    case .pin: .inspectorSectionPin
    }
  }
}

extension TabStyle.Visibility {
  var title: LocalizedStringResource {
    switch self {
    case .always: .inspectorShowAlways
    case .hover: .inspectorShowHover
    case .selected: .inspectorShowSelected
    case .hoverOrSelected: .inspectorShowHoverOrSelected
    case .never: .inspectorShowNever
    }
  }
}

extension TabStyle.SymbolColor {
  var title: LocalizedStringResource {
    switch self {
    case .automatic: .inspectorColorAutomatic
    case .title: .inspectorColorTitle
    case .primary: .inspectorColorPrimary
    case .secondary: .inspectorColorSecondary
    case .tertiary: .inspectorColorTertiary
    case .accent: .inspectorColorAccent
    }
  }
}

extension TabStyle.HoverShape {
  var title: LocalizedStringResource {
    switch self {
    case .none: .inspectorHoverShapeNone
    case .circle: .inspectorHoverShapeCircle
    case .roundedRectangle: .inspectorHoverShapeRoundedRectangle
    case .capsule: .inspectorHoverShapeCapsule
    }
  }

  var symbol: String {
    switch self {
    case .none: "circle.slash"
    case .circle: "circle"
    case .roundedRectangle: "app"
    case .capsule: "capsule"
    }
  }
}

extension TabStyle.SymbolWeight {
  var title: LocalizedStringResource {
    switch self {
    case .regular: .inspectorWeightRegular
    case .medium: .inspectorWeightMedium
    case .semibold: .inspectorWeightSemibold
    case .bold: .inspectorWeightBold
    }
  }
}

extension TabStyle.PinLayout {
  var title: LocalizedStringResource {
    switch self {
    case .inPlace: .inspectorPinLayoutInPlace
    case .leading: .inspectorPinLayoutLeading
    case .leadingCompact: .inspectorPinLayoutLeadingCompact
    }
  }
}
