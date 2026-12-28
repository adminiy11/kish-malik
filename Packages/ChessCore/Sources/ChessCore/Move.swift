/// A move from one square to another. Castling is the king moving two squares.
public struct Move: Hashable, Sendable {
  public let from: Square
  public let to: Square
  public let promotion: Role?

  public init(from: Square, to: Square, promotion: Role? = nil) {
    self.from = from
    self.to = to
    self.promotion = promotion
  }

  /// Reads a move as chess engines write it, such as "e2e4" or "a7a8q".
  public init?(uci: some StringProtocol) {
    guard (4...5).contains(uci.count),
      let from = Square(uci.prefix(2)),
      let to = Square(uci.dropFirst(2).prefix(2))
    else { return nil }
    var promotion: Role?
    if let letter = uci.dropFirst(4).first {
      promotion = Role(letter: letter)
      if promotion == nil { return nil }
    }
    self.init(from: from, to: to, promotion: promotion)
  }

  public var uci: String {
    from.name + to.name + (promotion.map { $0.letter.lowercased() } ?? "")
  }
}
