/// The squares that pieces attack, worked out once.
enum Attacks {
  static let king = steps([(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)])
  static let knight = steps([
    (1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2),
  ])
  static let whitePawn = steps([(-1, 1), (1, 1)])
  static let blackPawn = steps([(-1, -1), (1, -1)])

  static func pawn(_ side: Side, _ square: Square) -> SquareSet {
    side == .white ? whitePawn[square.index] : blackPawn[square.index]
  }

  // Rays that go up in the numbering of squares, and rays that go down.
  private static let north = ray(0, 1), east = ray(1, 0)
  private static let northEast = ray(1, 1), northWest = ray(-1, 1)
  private static let south = ray(0, -1), west = ray(-1, 0)
  private static let southEast = ray(1, -1), southWest = ray(-1, -1)

  static func rook(_ square: Square, _ occupied: SquareSet) -> SquareSet {
    up(north, square, occupied) | up(east, square, occupied)
      | down(south, square, occupied) | down(west, square, occupied)
  }

  static func bishop(_ square: Square, _ occupied: SquareSet) -> SquareSet {
    up(northEast, square, occupied) | up(northWest, square, occupied)
      | down(southEast, square, occupied) | down(southWest, square, occupied)
  }

  /// A ray up to and including the first piece in its way.
  private static func up(_ rays: [SquareSet], _ square: Square, _ occupied: SquareSet) -> SquareSet {
    let ray = rays[square.index]
    let blockers = ray.bits & occupied.bits
    if blockers == 0 { return ray }
    return ray - rays[blockers.trailingZeroBitCount]
  }

  private static func down(_ rays: [SquareSet], _ square: Square, _ occupied: SquareSet) -> SquareSet {
    let ray = rays[square.index]
    let blockers = ray.bits & occupied.bits
    if blockers == 0 { return ray }
    return ray - rays[63 - blockers.leadingZeroBitCount]
  }

  private static func steps(_ steps: [(Int, Int)]) -> [SquareSet] {
    Square.all.map { square in
      var set = SquareSet()
      for (dx, dy) in steps {
        let file = square.file + dx, rank = square.rank + dy
        if (0..<8).contains(file), (0..<8).contains(rank) { set.insert(Square(file: file, rank: rank)) }
      }
      return set
    }
  }

  private static func ray(_ dx: Int, _ dy: Int) -> [SquareSet] {
    Square.all.map { square in
      var set = SquareSet()
      var file = square.file + dx, rank = square.rank + dy
      while (0..<8).contains(file), (0..<8).contains(rank) {
        set.insert(Square(file: file, rank: rank))
        file += dx
        rank += dy
      }
      return set
    }
  }
}
