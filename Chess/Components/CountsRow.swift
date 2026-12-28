import ChessCore
import SwiftUI

/// How many there are of a few things, next to each other.
struct CountsRow: View {
  struct Item {
    let count: Int
    let label: LocalizedStringResource
    var color = Color.ink
    /// The colour that stands for it in a chart.
    var key: Color?
  }

  let counts: [Item]
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    if textSize.isAccessibilitySize {
      VStack(spacing: 4) {
        ForEach(Array(counts.enumerated()), id: \.offset) { _, item in
          HStack {
            label(item)
            Spacer()
            number(item)
          }
          .accessibilityElement(children: .combine)
        }
      }
    } else {
      HStack(alignment: .top) {
        ForEach(Array(counts.enumerated()), id: \.offset) { _, item in
          VStack(spacing: 0) {
            number(item)
            label(item).multilineTextAlignment(.center)
          }
          .frame(maxWidth: .infinity)
          .accessibilityElement(children: .combine)
        }
      }
    }
  }

  private func number(_ item: Item) -> some View {
    Text(verbatim: "\(item.count)").font(.app(.title, .bold)).foregroundStyle(item.color)
  }

  private func label(_ item: Item) -> some View {
    HStack(spacing: 6) {
      if let key = item.key { Circle().fill(key).frame(width: 9, height: 9) }
      Text(item.label).font(.app(.subheadline)).foregroundStyle(.inkSecondary)
    }
  }
}

extension CountsRow {
  init(_ tally: Tally, hasKeys: Bool = false) {
    counts = PlayerOutcome.allInOrder.map {
      Item(count: tally[$0], label: $0.label, key: hasKeys ? $0.color : nil)
    }
  }
}
