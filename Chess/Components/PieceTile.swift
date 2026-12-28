import ChessCore
import SwiftUI

/// A piece on a square of the board, as an illustration.
struct PieceTile: View {
  let piece: Piece
  @ScaledMetric(relativeTo: .body) private var size = 46

  var body: some View {
    Image(piece.picture)
      .resizable()
      .interpolation(.high)
      .padding(2)
      .frame(width: min(size, 72), height: min(size, 72))
      .background(BoardStyle.brown.dark.gradient, in: .rect(cornerRadius: 12))
      .accessibilityHidden(true)
  }
}

extension Opponent {
  /// The piece that stands for each opponent.
  var piece: Piece {
    switch self {
    case .salem: Piece(.black, .pawn)
    case .layla: Piece(.white, .pawn)
    case .noura: Piece(.black, .knight)
    case .fahd: Piece(.black, .bishop)
    case .rashid: Piece(.black, .rook)
    case .master: Piece(.black, .queen)
    }
  }
}

/// A picture, a title and a line about it, for rows of a list.
struct PieceRow: View {
  let piece: Piece
  let title: String
  let detail: String

  var body: some View {
    HStack(spacing: 14) {
      PieceTile(piece: piece)
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: title).font(.app(.body, .semibold))
        Text(verbatim: detail).font(.app(.subheadline)).foregroundStyle(.inkSecondary)
      }
      .multilineTextAlignment(.leading)
    }
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }
}

/// The player's picture: the white king in a circle.
struct PlayerPicture: View {
  @ScaledMetric private var size: CGFloat

  init(size: CGFloat) { _size = ScaledMetric(wrappedValue: size, relativeTo: .body) }

  var body: some View {
    let size = min(size, 120)
    Image(Piece(.white, .king).picture)
      .resizable()
      .interpolation(.high)
      .padding(size * 0.09)
      .frame(width: size, height: size)
      .background(BoardStyle.brown.dark.gradient, in: .circle)
      .accessibilityHidden(true)
  }
}
