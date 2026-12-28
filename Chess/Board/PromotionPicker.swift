import ChessCore
import SwiftUI

/// The pieces that a pawn can become, over the squares next to where it goes.
struct PromotionPicker: View {
  let side: Side
  /// The middle and the size of the square that the pawn goes to.
  let center: CGPoint
  let step: CGFloat
  let opensDown: Bool
  /// Whether to darken the view behind it, where the board fills that.
  var dims = true

  /// Called with nil to take the move back.
  let onChoice: (Role?) -> Void

  @AccessibilityFocusState private var isFocused: Bool

  var body: some View {
    let roles = opensDown ? Role.promotions : Role.promotions.reversed()
    ZStack {
      Color.black.opacity(dims ? 0.4 : 0)
        .clipShape(.rect(cornerRadius: 6))
        .contentShape(.rect)
        .onTapGesture { onChoice(nil) }
        .accessibilityHidden(true)
      VStack(spacing: 0) {
        ForEach(roles, id: \.self) { role in
          Button {
            onChoice(role)
          } label: {
            Image(Piece(side, role).picture)
              .resizable()
              .interpolation(.high)
              .frame(width: step, height: step)
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text(verbatim: .name(of: Piece(side, role))))
        }
      }
      .background(Color(red: 0.93, green: 0.85, blue: 0.70), in: .rect(cornerRadius: step * 0.16))
      .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
      .position(x: center.x, y: center.y + (opensDown ? 1.5 : -1.5) * step)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text(.promoteTo))
      .accessibilityAddTraits(.isModal)
      .accessibilityAction(.escape) { onChoice(nil) }
      .accessibilityFocused($isFocused)
    }
    .onAppear { isFocused = true }
  }
}
