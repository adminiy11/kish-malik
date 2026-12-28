import ChessCore
import SwiftUI

/// Names every square for VoiceOver and Voice Control, and lets them move pieces.
struct BoardAccessibility: View {
  /// Where a square is on the screen.
  let frame: (Square) -> CGRect
  let orientation: Side
  let position: Position
  let selected: Square?
  let targets: SquareSet
  let activate: ((Square) -> Void)?

  var body: some View {
    ZStack {
      ForEach(0..<64, id: \.self) { index in
        // From the top left, as the player sees it.
        let square = Square(index ^ (orientation == .white ? 56 : 7))
        let frame = frame(square)
        element(square)
          .frame(width: max(frame.width, 1), height: max(frame.height, 1))
          .position(x: frame.midX, y: frame.midY)
          .accessibilitySortPriority(Double(64 - index))
      }
    }
    .allowsHitTesting(false)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(.board))
  }

  @ViewBuilder private func element(_ square: Square) -> some View {
    let label = Color.clear
      .accessibilityElement()
      .accessibilityLabel(Text(verbatim: name(square)))
      .accessibilityIdentifier(square.name)
      .accessibilityAddTraits(square == selected ? .isSelected : [])
    if let activate {
      label
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { activate(square) }
    } else {
      label
    }
  }

  private func name(_ square: Square) -> String {
    [
      square.name,
      position.piece(at: square).map(String.name) ?? String(localized: .emptySquare),
      targets.contains(square) ? String(localized: .canMoveHere) : "",
    ].asList
  }
}
