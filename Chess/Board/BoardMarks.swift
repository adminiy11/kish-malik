import ChessCore
import SwiftUI

/// What is drawn on the board, below the pieces.
struct BoardMarks: View {
  let geometry: BoardGeometry
  let style: BoardStyle
  let lastMove: Move?
  let highlight: BoardContent.Highlight?
  let selected: Square?
  let targets: SquareSet
  let position: Position
  let hovered: Square?
  let showsCoordinates: Bool

  var body: some View {
    ZStack {
      if let lastMove {
        ForEach([lastMove.from, lastMove.to], id: \.self) { square in
          if square != highlight?.square { fill(square, .lastMove) }
        }
      }
      if let highlight { fill(highlight.square, highlight.color) }
      if let selected { fill(selected, .selectedSquare) }
      if position.isCheck { checkGlow }
      if showsCoordinates { coordinates }
      ForEach(Array(targets), id: \.self) { square in
        target(square).position(geometry.center(square))
      }
      if let hovered {
        Rectangle()
          .fill(.white.opacity(0.28))
          .strokeBorder(.white.opacity(0.9), lineWidth: max(2, geometry.step * 0.06))
          .frame(width: geometry.step, height: geometry.step)
          .position(geometry.center(hovered))
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func fill(_ square: Square, _ color: Color) -> some View {
    color
      .frame(width: geometry.step, height: geometry.step)
      .position(geometry.center(square))
      .transition(.opacity.animation(.easeOut(duration: 0.16)))
  }

  private var checkGlow: some View {
    CheckGlow()
      .frame(width: geometry.step * 1.4, height: geometry.step * 1.4)
      .position(geometry.center(position.king(of: position.turn)))
      .transition(.opacity.animation(.easeOut(duration: 0.25)))
  }

  /// A dot on a free square, and a ring around a piece that can be taken.
  @ViewBuilder private func target(_ square: Square) -> some View {
    if position.piece(at: square) == nil {
      Circle().fill(Color.legalMove).frame(width: geometry.step * 0.3, height: geometry.step * 0.3)
    } else {
      Circle()
        .strokeBorder(Color.legalMove, lineWidth: geometry.step * 0.09)
        .frame(width: geometry.step * 0.96, height: geometry.step * 0.96)
    }
  }

  /// Below and left of the squares, where no piece covers them.
  private var coordinates: some View {
    ForEach(0..<8, id: \.self) { i in
      let rank = geometry.square(column: 0, row: i)
      let file = geometry.square(column: i, row: 7)
      Text(verbatim: "\(rank.rank + 1)")
        .position(x: geometry.frame * 0.47, y: geometry.center(rank).y)
      Text(verbatim: file.fileName)
        .position(x: geometry.center(file).x, y: geometry.size - geometry.frame * 0.47)
    }
    .font(.custom(AppFont.name, fixedSize: geometry.step * 0.2).weight(.semibold))
    .foregroundStyle(style.coordinate)
  }
}

extension Color {
  static let lastMove = saffron.opacity(0.5)
  static let selectedSquare = saffron.opacity(0.62)
  static let legalMoveInk = Color(red: 0.125, green: 0.07, blue: 0.03)
  static let legalMove = legalMoveInk.opacity(0.42)
}

/// Behind a king in check, wider than its square.
struct CheckGlow: View {
  var body: some View {
    EllipticalGradient(
      stops: [
        .init(color: Color(red: 1, green: 0.1, blue: 0.08).opacity(0.8), location: 0),
        .init(color: Color(red: 0.9, green: 0.05, blue: 0.05).opacity(0.6), location: 0.45),
        .init(color: Color(red: 0.7, green: 0, blue: 0).opacity(0), location: 1),
      ], endRadiusFraction: 0.68 / 1.4)
  }
}

/// An arrow from the middle of one square to the middle of another.
nonisolated struct ArrowShape: Shape {
  let from: CGPoint
  let to: CGPoint
  let step: CGFloat

  func path(in rect: CGRect) -> Path {
    let length = hypot(to.x - from.x, to.y - from.y)
    let width = step * 0.17
    let head = step * 0.42
    var path = Path()
    // Along the x-axis first.
    let start = step * 0.2
    let neck = length - head
    path.addLines([
      CGPoint(x: start, y: -width / 2), CGPoint(x: neck, y: -width / 2),
      CGPoint(x: neck, y: -head * 0.55), CGPoint(x: length, y: 0),
      CGPoint(x: neck, y: head * 0.55), CGPoint(x: neck, y: width / 2),
      CGPoint(x: start, y: width / 2),
    ])
    path.closeSubpath()
    path.addEllipse(in: CGRect(x: start - width / 2, y: -width / 2, width: width, height: width))
    return path.applying(
      CGAffineTransform(translationX: from.x, y: from.y)
        .rotated(by: atan2(to.y - from.y, to.x - from.x)))
  }
}
