import ChessCore
import SwiftUI

/// The moves in chess notation. Always left to right, also in Arabic.
struct MoveStrip: View {
  let game: Game
  let ply: Int
  let show: (Int) -> Void

  /// The colour of the text of a move, by its index. Nil for the usual one.
  let color: (Int) -> Color?

  /// The move in the middle of the strip.
  @State private var centered: Int?

  init(
    game: Game, ply: Int, show: @escaping (Int) -> Void,
    color: @escaping (Int) -> Color? = { _ in nil }
  ) {
    self.game = game
    self.ply = ply
    self.show = show
    self.color = color
  }

  var body: some View {
    HStack(spacing: 0) {
      step(.previousMove, "chevron.left", to: ply - 1)
      if game.moves.isEmpty {
        Text(.noMovesYet)
          .font(.app(.subheadline))
          .foregroundStyle(.inkSecondary)
          .frame(maxWidth: .infinity)
      } else {
        moves
      }
      step(.nextMove, "chevron.right", to: ply + 1)
    }
    .frame(minHeight: 48)
    .padding(.horizontal, 6)
    .environment(\.layoutDirection, .leftToRight)
  }

  private func step(_ label: LocalizedStringResource, _ symbol: String, to ply: Int) -> some View {
    Button {
      show(ply)
    } label: {
      Label(label, systemImage: symbol)
        .labelStyle(.iconOnly)
        .fontWeight(.semibold)
        .opacity((0...game.ply).contains(ply) ? 1 : 0.3)
        .frame(width: 48, height: 48)
        .contentShape(.rect)
    }
    .disabled(!(0...game.ply).contains(ply))
  }

  private var moves: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 2) {
        ForEach(1...game.ply, id: \.self) { ply in
          HStack(spacing: 2) {
            if ply % 2 == 1 {
              Text(verbatim: "\((ply + 1) / 2).")
                .font(.app(.subheadline))
                .foregroundStyle(.inkSecondary)
                .padding(.leading, 8)
                .accessibilityHidden(true)
            }
            Button {
              show(ply)
            } label: {
              Text(verbatim: game.moves[ply - 1].san)
                .font(.appText(.callout, .semibold))
                .foregroundStyle(color(ply - 1) ?? (ply == self.ply ? .accent : .ink))
                .padding(.horizontal, 8)
                .frame(minWidth: 40, minHeight: 40)
                .background(
                  ply == self.ply ? Color.accent.opacity(0.22) : .clear, in: .rect(cornerRadius: 10)
                )
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(ply == self.ply ? .isSelected : [])
          }
        }
      }
      .scrollTargetLayout()
      .padding(.horizontal, 4)
    }
    .scrollIndicators(.hidden)
    .scrollPosition(id: $centered, anchor: .center)
    // Not before the first layout, when there is nothing to scroll yet.
    .task { centered = ply }
    .onChange(of: [ply, game.ply]) {
      withAnimation(.easeOut(duration: 0.2)) { centered = ply }
    }
    .frame(height: 48)
  }
}
