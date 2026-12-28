/// The pieces on a board on the screen. Each keeps its identity while it moves,
/// so that a change of position can be shown as movement.
public struct PieceLayout: Equatable, Sendable {
  public struct Item: Identifiable, Equatable, Sendable {
    public let id: Int
    public fileprivate(set) var piece: Piece
    public fileprivate(set) var square: Square
  }

  public private(set) var items: [Item] = []
  private var nextID = 0

  public init(_ position: Position) { update(to: position) }

  public func item(at square: Square) -> Item? { items.first { $0.square == square } }

  /// Moves as few pieces as possible to show `position`, which can be any number
  /// of moves away in either direction.
  public mutating func update(to position: Position) {
    var missing = Dictionary(uniqueKeysWithValues: position.pieces.map { ($0.square, $0.piece) })
    var free: [Int] = []
    for (i, item) in items.enumerated() {
      if missing[item.square] == item.piece {
        missing[item.square] = nil
      } else {
        free.append(i)
      }
    }

    func fill(where canBecome: (Item, Square, Piece) -> Bool) {
      for (square, piece) in missing.sorted(by: { $0.key < $1.key }) {
        let candidates = free.filter { canBecome(items[$0], square, piece) }
        guard let i = candidates.min(by: {
          distance(items[$0].square, square) < distance(items[$1].square, square)
        }) else { continue }
        items[i].piece = piece
        items[i].square = square
        free.removeAll { $0 == i }
        missing[square] = nil
      }
    }
    fill { item, _, piece in item.piece == piece }
    // A pawn that promotes, or a promotion that is taken back.
    fill { item, square, piece in
      item.piece.side == piece.side && (item.piece.role == .pawn) != (piece.role == .pawn)
        && abs(item.square.rank - square.rank) == 1
        && (SquareSet.backRanks.contains(square) || SquareSet.backRanks.contains(item.square))
    }

    let gone = Set(free.map { items[$0].id })
    items.removeAll { gone.contains($0.id) }
    for (square, piece) in missing.sorted(by: { $0.key < $1.key }) {
      items.append(Item(id: nextID, piece: piece, square: square))
      nextID += 1
    }
  }

  private func distance(_ a: Square, _ b: Square) -> Int {
    max(abs(a.file - b.file), abs(a.rank - b.rank))
  }
}
