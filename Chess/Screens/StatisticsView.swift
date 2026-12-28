import ChessCore
import SwiftUI

/// The player's results against the computer, in all and at each level, and with
/// puzzles.
struct StatisticsView: View {
  @Environment(AppStore.self) private var store
  @Environment(PuzzleStore.self) private var puzzles

  var body: some View {
    let statistics = Statistics(store.history)
    List {
      if statistics.overall.total > 0 {
        Section {
          VStack(spacing: 14) {
            CountsRow(statistics.overall, hasKeys: true)
            OutcomeBar(tally: statistics.overall)
          }
          .padding(.vertical, 8)
        }
        .cardRows()
        Section {
          ForEach(statistics.opponents) { OpponentRow(entry: $0) }
        } header: {
          SectionTitle(.winsPerLevel)
        }
        .cardRows()
      }
      if puzzles.hasProgress {
        Section {
          CountsRow(counts: [
            .init(count: puzzles.rating, label: .yourRating),
            .init(count: puzzles.solvedCount, label: .solvedPuzzles),
            .init(count: puzzles.streak, label: .daysInRow),
          ])
          .padding(.vertical, 8)
        } header: {
          SectionTitle(.puzzles)
        }
        .cardRows()
      }
    }
    .cardList()
    .overlay {
      if statistics.overall.total == 0, !puzzles.hasProgress {
        ContentUnavailableView {
          Label(.noStatistics, systemImage: "chart.bar.fill").font(.app(.title2, .bold))
        } description: {
          Text(.noStatisticsDetail).font(.app(.body)).foregroundStyle(.inkSecondary)
        }
      }
    }
    .navigationTitle(Text(.statistics))
    .navigationBarTitleDisplayMode(.inline)
  }
}

extension PlayerOutcome {
  static let allInOrder: [PlayerOutcome] = [.won, .drawn, .lost]

  var label: LocalizedStringResource {
    switch self {
    case .won: .wins
    case .drawn: .draws
    case .lost: .losses
    }
  }

  var color: Color {
    switch self {
    case .won: .accent
    case .drawn: .drawn
    case .lost: .lost
    }
  }
}

/// The share of each outcome. The numbers above it say the same.
private struct OutcomeBar: View {
  let tally: Tally

  var body: some View {
    let outcomes = PlayerOutcome.allInOrder.filter { tally[$0] > 0 }
    GeometryReader { proxy in
      let spacing: CGFloat = 3
      let width = proxy.size.width - spacing * CGFloat(outcomes.count - 1)
      HStack(spacing: spacing) {
        ForEach(outcomes, id: \.self) { outcome in
          outcome.color.frame(width: width * CGFloat(tally[outcome]) / CGFloat(tally.total))
        }
      }
    }
    .frame(height: 12)
    .clipShape(.capsule)
    .accessibilityHidden(true)
  }
}

private struct OpponentRow: View {
  let entry: Statistics.Entry
  @Environment(\.dynamicTypeSize) private var textSize
  @ScaledMetric(relativeTo: .body) private var nameWidth = 114
  @ScaledMetric(relativeTo: .subheadline) private var percentageWidth = 44

  var body: some View {
    let percentage = entry.tally.winPercentage
    let name = Text(verbatim: .name(of: entry.opponent)).font(.app(.body, .semibold))
    let value = Text(verbatim: "\(percentage)%".isolated)
      .font(.app(.subheadline)).foregroundStyle(.inkSecondary)
    HStack(spacing: 14) {
      PieceTile(piece: entry.opponent.piece)
      if textSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 6) {
          name
          value
          meter(percentage)
        }
      } else {
        name.lineLimit(1).minimumScaleFactor(0.8).frame(width: nameWidth, alignment: .leading)
        meter(percentage)
        value.frame(minWidth: percentageWidth, alignment: .trailing)
      }
    }
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }

  private func meter(_ percentage: Int) -> some View {
    GeometryReader { proxy in
      Capsule().fill(Color.track)
        .overlay(alignment: .leading) {
          Capsule().fill(.accent).frame(width: proxy.size.width * CGFloat(percentage) / 100)
        }
    }
    .frame(height: 8)
    .accessibilityHidden(true)
  }
}
