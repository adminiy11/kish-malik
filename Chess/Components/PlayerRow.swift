import ChessCore
import SwiftUI

/// A player's name, the pieces they captured, and a mark when it's their turn.
struct PlayerRow: View {
  let match: Match
  let side: Side
  let ply: Int
  let style: BoardStyle

  private var isComputer: Bool { side != match.setup.playerSide }
  private var isToMove: Bool { !match.game.isOver && match.game.position(at: ply).turn == side }

  var body: some View {
    let captured = match.game.captured(by: side, at: ply)
    let lead = match.game.materialLead(of: side, at: ply)
    let name = String.player(side, in: match)
    HStack(spacing: 10) {
      Capsule()
        .fill(isToMove ? Color.accent : .clear)
        .frame(width: 4, height: 22)
      // Next to a clock and many captured pieces, there is only room for the level.
      ViewThatFits(in: .horizontal) {
        content(name, captured, lead)
        if isComputer, let opponent = match.setup.opponent {
          content(.name(of: opponent), captured, lead)
        }
      }
      if let clock = match.clock {
        ClockFace(clock: clock, side: side, isToMove: isToMove)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .frame(minHeight: 44)
    .padding(.horizontal, 18)
    .animation(.easeOut(duration: 0.2), value: isToMove)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: description(name, captured, lead)))
  }

  /// Where room runs out, the pieces move closer together first, then the name
  /// shrinks. The lead always keeps its size.
  private func content(_ name: String, _ captured: [Role], _ lead: Int) -> some View {
    HStack(spacing: 0) {
      Text(verbatim: name)
        .font(.appText(.body, isToMove ? .bold : .medium))
        .foregroundStyle(isToMove ? .ink : .inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .layoutPriority(1)
      Spacer(minLength: 10).layoutPriority(-1)
      HStack(spacing: 6) {
        if lead > 0 {
          Text(verbatim: "+\(lead)")
            .font(.app(.subheadline))
            .foregroundStyle(.inkSecondary)
            .fixedSize()
            .environment(\.layoutDirection, .leftToRight)
        }
        if !captured.isEmpty {
          CapturedPieces(roles: captured, side: side.opposite, color: style.dark)
        }
      }
    }
  }

  private func description(_ name: String, _ captured: [Role], _ lead: Int) -> String {
    let isPerson = side == match.setup.playerSide && match.setup.opponent != nil
    let pieces = CapturedPiecesLayout.grouped(captured).map { String.name(of: Piece(side.opposite, $0)) }.asList
    return [
      name,
      isToMove ? String(localized: isPerson ? .yourTurn : .toMove) : "",
      match.clock.map { ClockFace.text($0.left(side)) } ?? "",
      captured.isEmpty ? "" : String(localized: .captured(pieces: pieces)),
      lead > 0 ? String(localized: .materialLead(points: "\(lead)")) : "",
    ].asList
  }
}

private struct CapturedPieces: View {
  let roles: [Role]
  let side: Side
  let color: Color

  var body: some View {
    let roles = CapturedPiecesLayout.grouped(roles)
    CapturedPiecesLayout(roles: roles) {
      ForEach(Array(roles.enumerated()), id: \.offset) { _, role in
        Image(Piece(side, role).picture).resizable().interpolation(.high)
      }
    }
    // Neither colour of piece shows on both a light and a dark background.
    .background(color.gradient, in: .rect(cornerRadius: 7))
    .environment(\.layoutDirection, .leftToRight)
  }
}

/// Pieces in a row, those of a kind mostly behind each other. They move closer
/// together where there is less room.
struct CapturedPiecesLayout: Layout {
  static let pieceSize: CGFloat = 25
  static let height: CGFloat = 28
  static let padding: CGFloat = 4
  /// How close together the pieces can move, as a share of their usual distance.
  static let tightest: CGFloat = 0.3

  /// In the order of `grouped`.
  let roles: [Role]

  /// Each kind together, the most valuable first.
  static func grouped(_ roles: [Role]) -> [Role] {
    Role.allCases.reversed().flatMap { kind in roles.filter { $0 == kind } }
  }

  /// From the start of each piece to the start of the next.
  private var steps: [CGFloat] {
    zip(roles, roles.dropFirst()).map { $0 != $1 ? 19 : $0 == .pawn ? 5 : 7 }
  }

  private func width(_ closeness: CGFloat) -> CGFloat {
    2 * Self.padding + Self.pieceSize + closeness * steps.reduce(0, +)
  }

  /// All the room the pieces take of `available`, or what they would like if nil.
  func width(in available: CGFloat?) -> CGFloat {
    roles.isEmpty ? 0 : min(max(available ?? .infinity, width(Self.tightest)), width(1))
  }

  /// Where each piece starts in a row of `width`.
  func starts(in width: CGFloat) -> [CGFloat] {
    if roles.isEmpty { return [] }
    let spread = steps.reduce(0, +)
    let closeness = spread == 0 ? 1 : (width - self.width(0)) / spread
    return steps.reduce(into: [Self.padding]) { $0.append($0.last! + $1 * closeness) }
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    CGSize(width: width(in: proposal.width), height: Self.height)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for (subview, start) in zip(subviews, starts(in: bounds.width)) {
      subview.place(
        at: CGPoint(x: bounds.minX + start, y: bounds.midY), anchor: .leading,
        proposal: ProposedViewSize(width: Self.pieceSize, height: Self.pieceSize))
    }
  }
}

/// The time left of one player.
private struct ClockFace: View {
  let clock: GameClock
  let side: Side
  let isToMove: Bool

  var body: some View {
    if clock.running == side {
      TimelineView(.periodic(from: .now, by: 0.1)) { _ in face(clock.left(side)) }
    } else {
      face(clock.left(side))
    }
  }

  private func face(_ left: Duration) -> some View {
    let isLow = left < .seconds(20)
    return Text(verbatim: Self.text(left))
      .font(.clock)
      .fixedSize()
      .foregroundStyle(isToMove ? (isLow ? Color.appBackground : .onAccent) : .ink)
      .padding(.horizontal, 12)
      .padding(.vertical, 4)
      .background(
        isToMove ? (isLow ? Color.blunder : .accent) : .card, in: .rect(cornerRadius: 10)
      )
      .environment(\.layoutDirection, .leftToRight)
  }

  /// Minutes and seconds, with tenths when time is short.
  static func text(_ left: Duration) -> String {
    let tenths = left.milliseconds / 100
    let seconds = tenths / 10
    let twoDigits = seconds % 60 < 10 ? "0\(seconds % 60)" : "\(seconds % 60)"
    return seconds < 20 ? "0:\(twoDigits).\(tenths % 10)" : "\(seconds / 60):\(twoDigits)"
  }
}
