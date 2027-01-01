import SwiftUI
import TabKit

/// A slider for a size in points, with its value at the trailing end.
struct PointsRow: View {
  let title: LocalizedStringResource
  @Binding var value: CGFloat
  let range: ClosedRange<CGFloat>
  var step: CGFloat = 1

  var body: some View {
    LabeledContent {
      Slider(value: $value, in: range, step: step)
        .frame(width: 96)
        .accessibilityLabel(Text(title))
      Text(.inspectorPoints(value: Double(value).formatted(.number.precision(.fractionLength(0...1)))))
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .frame(width: 44, alignment: .trailing)
    } label: {
      Text(title)
    }
  }
}

struct SideRow: View {
  let title: LocalizedStringResource
  @Binding var side: TabStyle.Side

  var body: some View {
    Picker(selection: $side) {
      ForEach(TabStyle.Side.allCases, id: \.self) { Text($0.title) }
    } label: {
      Text(title)
    }
    .pickerStyle(.segmented)
  }
}
