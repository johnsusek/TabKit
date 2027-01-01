import SwiftUI
import TabKit

/// Edits the shared tab settings, starting from the default style.
struct InspectorView: View {
  @Bindable var playground: Playground
  let strip: TabStrip

  private static let orders: [[TabStyle.Control]] = [
    [.close, .buttons, .pin], [.close, .pin, .buttons], [.buttons, .close, .pin],
    [.buttons, .pin, .close], [.pin, .close, .buttons], [.pin, .buttons, .close]
  ]

  private var current: TabStyle { playground.style ?? TabStyle() }

  private func style<Value>(_ keyPath: WritableKeyPath<TabStyle, Value>) -> Binding<Value> {
    Binding {
      current[keyPath: keyPath]
    } set: { value in
      var edited = current
      edited[keyPath: keyPath] = value
      playground.style = edited == TabStyle() ? nil : edited
    }
  }

  /// One value for the close, reload and pin buttons alike. It shows the close button's until it is changed.
  private func shared<Value>(_ keyPath: WritableKeyPath<TabStyle.ControlStyle, Value>) -> Binding<Value> {
    Binding {
      current.close[keyPath: keyPath]
    } set: { value in
      var edited = current
      edited.close[keyPath: keyPath] = value
      edited.buttons[keyPath: keyPath] = value
      edited.pin[keyPath: keyPath] = value
      playground.style = edited == TabStyle() ? nil : edited
    }
  }

  var body: some View {
    Form {
      Section {
        SideRow(title: .inspectorSectionClose, side: style(\.close.side))
        SideRow(title: .inspectorSectionReload, side: style(\.buttons.side))
        SideRow(title: .inspectorSectionPin, side: style(\.pin.side))

        Picker(selection: style(\.order)) {
          ForEach(Self.orders, id: \.self) { order in
            Text(order.map { String(localized: $0.title) }.formatted(.list(type: .and, width: .narrow)))
          }
        } label: {
          Text(.inspectorOrder)
        }
      } header: {
        Text(.inspectorSide)
      }

      Section {
        Picker(selection: shared(\.visibility)) {
          ForEach(TabStyle.Visibility.allCases, id: \.self) { Text($0.title) }
        } label: {
          Text(.inspectorShow)
        }

        PointsRow(title: .inspectorSymbolSize, value: shared(\.symbolSize), range: 6...18, step: 0.5)

        Picker(selection: shared(\.hoverShape)) {
          ForEach(TabStyle.HoverShape.allCases, id: \.self) { shape in
            Label { Text(shape.title) } icon: { Image(systemName: shape.symbol) }
              .labelStyle(.iconOnly)
          }
        } label: {
          Text(.inspectorHoverShape)
        }
        .pickerStyle(.segmented)

        PointsRow(title: .inspectorSpacing, value: style(\.controlSpacing), range: 14...40)
        PointsRow(title: .inspectorInset, value: style(\.controlInset), range: 6...24)
        PointsRow(title: .inspectorHitSize, value: style(\.controlSize), range: 14...30)
        PointsRow(title: .inspectorHoverSize, value: style(\.hoverSize), range: 12...30)

        Picker(selection: style(\.symbolWeight)) {
          ForEach(TabStyle.SymbolWeight.allCases, id: \.self) { Text($0.title) }
        } label: {
          Text(.inspectorWeight)
        }

        Picker(selection: style(\.symbolColor)) {
          ForEach(TabStyle.SymbolColor.allCases, id: \.self) { Text($0.title) }
        } label: {
          Text(.inspectorColor)
        }
      } header: {
        Text(.inspectorSectionControls)
      }

      Section {
        Toggle(isOn: style(\.centersTitle)) { Text(.inspectorCentersTitle) }
        Toggle(isOn: style(\.iconSharesControlSlot)) { Text(.inspectorIconSharesSlot) }
        SideRow(title: .inspectorDotSide, side: style(\.dotSide))
        PointsRow(title: .inspectorIconSize, value: style(\.iconSize), range: 10...20)
        PointsRow(title: .inspectorIconSpacing, value: style(\.iconSpacing), range: 0...12, step: 0.5)
        PointsRow(title: .inspectorTitleGap, value: style(\.titleGap), range: 0...12)
        PointsRow(title: .inspectorEdgePadding, value: style(\.edgePadding), range: 0...24)
      } header: {
        Text(.inspectorSectionTitle)
      }

      Section {
        PointsRow(title: .inspectorHeight, value: style(\.height), range: 24...44)
        PointsRow(title: .inspectorTrackInset, value: style(\.trackInset), range: 0...6)
        PointsRow(title: .inspectorSelectionInset, value: style(\.selectionInset), range: 0...6)
        PointsRow(title: .inspectorDividerHeight, value: style(\.dividerHeight), range: 0...30)
        // Centered tabs have their own floor, and only they widen the selected tab.
        PointsRow(title: .inspectorMinimumWidth, value: centersTabs ? style(\.centeredMinimumWidth) : $playground.minimumTabWidth, range: (centersTabs ? 48 : 68)...320)
        PointsRow(title: .inspectorSelectedMinimumWidth, value: $playground.selectedTabMinimumWidth, range: 128...480)
          .disabled(!centersTabs)
        PointsRow(title: .inspectorTitledMinimumWidth, value: style(\.titledMinimumWidth), range: 48...200)
        Toggle(isOn: style(\.fillsHoveredTab)) { Text(.inspectorHoverFill) }
      } header: {
        Text(.inspectorSectionTab)
      }

      Section {
        Toggle(isOn: style(\.pinsFromTab)) { Text(.inspectorPinsFromTab) }

        Picker(selection: style(\.pinnedVisibility)) {
          ForEach(TabStyle.Visibility.allCases, id: \.self) { Text($0.title) }
        } label: {
          Text(.inspectorPinnedShow)
        }

        Picker(selection: style(\.pinLayout)) {
          ForEach(TabStyle.PinLayout.allCases, id: \.self) { Text($0.title) }
        } label: {
          Text(.inspectorPinLayout)
        }
        .pickerStyle(.segmented)

        PointsRow(title: .inspectorPinnedWidth, value: style(\.pinnedCompactWidth), range: 28...72)
          .disabled(current.pinLayout != .leadingCompact)
        Toggle(isOn: style(\.closesPinnedTabs)) { Text(.inspectorClosesPinned) }
      } header: {
        Text(.inspectorSectionPinned)
      }
    }
    .formStyle(.grouped)
    .controlSize(.small)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      HStack {
        Button { playground.reset() } label: { Text(.inspectorReset) }
        Spacer()
        Button { playground.copySettings(comparedTo: strip) } label: { Text(.inspectorCopy) }
      }
      .disabled(!playground.isCustom)
      .padding(10)
      .background(.bar)
    }
  }

  private var centersTabs: Bool {
    _ = playground.revision
    return strip.centersTabs
  }
}
