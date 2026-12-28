/// The pieces on the board, whose turn it is, and what else the rules need.
public struct Position: Hashable, Sendable {
  private(set) var pawns = SquareSet()
  private(set) var knights = SquareSet()
  private(set) var bishops = SquareSet()
  private(set) var rooks = SquareSet()
  private(set) var queens = SquareSet()
  private(set) var kings = SquareSet()
  private(set) var white = SquareSet()
  private(set) var black = SquareSet()

  public internal(set) var turn: Side = .white

  /// The rooks that may still castle.
  var castlingRooks = SquareSet()

  /// The square behind a pawn that has just moved two squares.
  var enPassant: Square?

  /// Moves by either side since the last capture or pawn move.
  public internal(set) var halfmoves = 0
  public internal(set) var fullmoves = 1

  init() {}

  public static let initial = try! Position(
    fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")

  // MARK: The board

  var occupied: SquareSet { white | black }

  func squares(of side: Side) -> SquareSet { side == .white ? white : black }

  func squares(of role: Role) -> SquareSet {
    switch role {
    case .pawn: pawns
    case .knight: knights
    case .bishop: bishops
    case .rook: rooks
    case .queen: queens
    case .king: kings
    }
  }

  public func role(at square: Square) -> Role? {
    if !occupied.contains(square) { return nil }
    if pawns.contains(square) { return .pawn }
    if knights.contains(square) { return .knight }
    if bishops.contains(square) { return .bishop }
    if rooks.contains(square) { return .rook }
    return queens.contains(square) ? .queen : .king
  }

  public func piece(at square: Square) -> Piece? {
    guard let role = role(at: square) else { return nil }
    return Piece(white.contains(square) ? .white : .black, role)
  }

  /// Every piece with its square, from a1 to h8.
  public var pieces: [(square: Square, piece: Piece)] {
    occupied.map { ($0, piece(at: $0)!) }
  }

  public func king(of side: Side) -> Square { (kings & squares(of: side)).first! }

  mutating func put(_ piece: Piece?, at square: Square) {
    remove(at: square)
    guard let piece else { return }
    if piece.side == .white { white.insert(square) } else { black.insert(square) }
    switch piece.role {
    case .pawn: pawns.insert(square)
    case .knight: knights.insert(square)
    case .bishop: bishops.insert(square)
    case .rook: rooks.insert(square)
    case .queen: queens.insert(square)
    case .king: kings.insert(square)
    }
  }

  private mutating func remove(at square: Square) {
    pawns.remove(square)
    knights.remove(square)
    bishops.remove(square)
    rooks.remove(square)
    queens.remove(square)
    kings.remove(square)
    white.remove(square)
    black.remove(square)
  }

  // MARK: Check

  /// Whether one of `attackers` attacks `square`, with pieces on `occupied`.
  private func isAttacked(
    _ square: Square, by side: Side, attackers: SquareSet, occupied: SquareSet
  ) -> Bool {
    if Attacks.knight[square.index].intersects(attackers & knights) { return true }
    if Attacks.king[square.index].intersects(attackers & kings) { return true }
    // A pawn attacks this square if a pawn of the other side here would attack it.
    if Attacks.pawn(side.opposite, square).intersects(attackers & pawns) { return true }
    let straight = attackers & (rooks | queens)
    if !straight.isEmpty, Attacks.rook(square, occupied).intersects(straight) { return true }
    let diagonal = attackers & (bishops | queens)
    return !diagonal.isEmpty && Attacks.bishop(square, occupied).intersects(diagonal)
  }

  func isAttacked(_ square: Square, by side: Side) -> Bool {
    isAttacked(square, by: side, attackers: squares(of: side), occupied: occupied)
  }

  public var isCheck: Bool { isAttacked(king(of: turn), by: turn.opposite) }
  public var isCheckmate: Bool { isCheck && !hasLegalMove }
  public var isStalemate: Bool { !isCheck && !hasLegalMove }

  // MARK: Moves

  /// Where the piece on `from` can go, if it belongs to the side to move.
  public func legalTargets(from: Square) -> SquareSet {
    let own = squares(of: turn)
    guard own.contains(from), let role = role(at: from) else { return .empty }
    var legal = SquareSet()
    for to in targets(of: role, from: from, own: own) where leavesKingSafe(role, from, to) {
      legal.insert(to)
    }
    if role == .king { legal = legal | castlingTargets(from: from) }
    return legal
  }

  /// Moves by the way that pieces go, which may still leave the king in check.
  private func targets(of role: Role, from: Square, own: SquareSet) -> SquareSet {
    switch role {
    case .knight: return Attacks.knight[from.index] - own
    case .bishop: return Attacks.bishop(from, occupied) - own
    case .rook: return Attacks.rook(from, occupied) - own
    case .queen: return (Attacks.bishop(from, occupied) | Attacks.rook(from, occupied)) - own
    case .king: return Attacks.king[from.index] - own
    case .pawn:
      var capturable = squares(of: turn.opposite)
      if let enPassant { capturable.insert(enPassant) }
      var targets = Attacks.pawn(turn, from) & capturable
      let forward = turn == .white ? 8 : -8
      // There is no pawn on the last rank, so both squares are on the board.
      let one = Square(from.index + forward)
      if !occupied.contains(one) {
        targets.insert(one)
        if from.rank == (turn == .white ? 1 : 6) {
          let two = Square(one.index + forward)
          if !occupied.contains(two) { targets.insert(two) }
        }
      }
      return targets
    }
  }

  private func leavesKingSafe(_ role: Role, _ from: Square, _ to: Square) -> Bool {
    var occupied = occupied
    var attackers = squares(of: turn.opposite)
    occupied.remove(from)
    occupied.insert(to)
    attackers.remove(to)
    if role == .pawn, to == enPassant {
      let captured = Square(file: to.file, rank: from.rank)
      occupied.remove(captured)
      attackers.remove(captured)
    }
    let king = role == .king ? to : king(of: turn)
    return !isAttacked(king, by: turn.opposite, attackers: attackers, occupied: occupied)
  }

  private func castlingTargets(from king: Square) -> SquareSet {
    var targets = SquareSet()
    let rooks = castlingRooks & squares(of: turn)
    if rooks.isEmpty || isCheck { return targets }
    for rook in rooks {
      let step = rook.file > king.file ? 1 : -1
      let between = stride(from: king.file + step, to: rook.file, by: step)
      let isFree = between.allSatisfy { !occupied.contains(Square(file: $0, rank: king.rank)) }
      let path = [king.file + step, king.file + 2 * step].map { Square(file: $0, rank: king.rank) }
      if isFree, path.allSatisfy({ !isAttacked($0, by: turn.opposite) }) { targets.insert(path[1]) }
    }
    return targets
  }

  /// Every legal move. A pawn that promotes has one move for each piece.
  public var legalMoves: [Move] {
    var moves: [Move] = []
    for from in squares(of: turn) {
      let isPawn = pawns.contains(from)
      for to in legalTargets(from: from) {
        if isPawn, SquareSet.backRanks.contains(to) {
          for role in Role.promotions { moves.append(Move(from: from, to: to, promotion: role)) }
        } else {
          moves.append(Move(from: from, to: to))
        }
      }
    }
    return moves
  }

  public var hasLegalMove: Bool {
    squares(of: turn).contains { !legalTargets(from: $0).isEmpty }
  }

  /// Whether moving from `from` to `to` needs a choice of a piece.
  public func isPromotion(from: Square, to: Square) -> Bool {
    pawns.contains(from) && SquareSet.backRanks.contains(to)
  }

  /// Castling can also be given as the king taking its own rook. This turns it
  /// into the usual form.
  public func normalized(_ move: Move) -> Move {
    guard kings.contains(move.from), castlingRooks.contains(move.to),
      piece(at: move.from)?.side == piece(at: move.to)?.side
    else { return move }
    let file = move.to.file > move.from.file ? 6 : 2
    return Move(from: move.from, to: Square(file: file, rank: move.from.rank))
  }

  public func isLegal(_ move: Move) -> Bool {
    let move = normalized(move)
    guard legalTargets(from: move.from).contains(move.to) else { return false }
    if isPromotion(from: move.from, to: move.to) {
      return move.promotion.map(Role.promotions.contains) ?? false
    }
    return move.promotion == nil
  }

  /// The piece that a legal move takes.
  public func captured(by move: Move) -> Role? {
    let move = normalized(move)
    if pawns.contains(move.from), move.to == enPassant { return .pawn }
    return role(at: move.to)
  }

  /// The position after `move`, which must be legal.
  public func playing(_ move: Move) -> Position {
    let move = normalized(move)
    guard let piece = piece(at: move.from) else { preconditionFailure("No piece to move") }
    let captured = captured(by: move)
    var next = self
    next.enPassant = nil
    next.halfmoves = piece.role == .pawn || captured != nil ? 0 : halfmoves + 1
    if turn == .black { next.fullmoves += 1 }
    next.turn = turn.opposite
    next.castlingRooks.remove(move.from)
    next.castlingRooks.remove(move.to)

    if piece.role == .pawn {
      if move.to == enPassant {
        next.put(nil, at: Square(file: move.to.file, rank: move.from.rank))
      } else if abs(move.to.rank - move.from.rank) == 2 {
        next.enPassant = Square((move.from.index + move.to.index) / 2)
      }
    } else if piece.role == .king {
      next.castlingRooks = next.castlingRooks - squares(of: turn)
      let distance = move.to.file - move.from.file
      if abs(distance) == 2 {
        let rank = move.from.rank
        next.put(nil, at: Square(file: distance > 0 ? 7 : 0, rank: rank))
        next.put(Piece(turn, .rook), at: Square(file: distance > 0 ? 5 : 3, rank: rank))
      }
    }
    next.put(nil, at: move.from)
    next.put(move.promotion.map { Piece(turn, $0) } ?? piece, at: move.to)
    return next
  }

  /// The move in standard notation, such as "Nf3+". The move must be legal.
  public func san(_ move: Move) -> String {
    let move = normalized(move)
    let role = role(at: move.from)!
    var text = ""
    if role == .king, abs(move.to.file - move.from.file) == 2 {
      text = move.to.file == 6 ? "O-O" : "O-O-O"
    } else {
      let captures = captured(by: move) != nil
      if role == .pawn {
        if captures { text = move.from.fileName }
      } else {
        text = String(role.letter) + origin(of: move, role: role)
      }
      if captures { text += "x" }
      text += move.to.name
      if let promotion = move.promotion { text += "=\(promotion.letter)" }
    }
    let next = playing(move)
    if next.isCheck { text += next.hasLegalMove ? "+" : "#" }
    return text
  }

  /// What tells a piece apart from others like it that could go to the same square.
  private func origin(of move: Move, role: Role) -> String {
    let others = (squares(of: turn) & squares(of: role))
      .filter { $0 != move.from && legalTargets(from: $0).contains(move.to) }
    if others.isEmpty { return "" }
    if others.allSatisfy({ $0.file != move.from.file }) { return move.from.fileName }
    if others.allSatisfy({ $0.rank != move.from.rank }) { return "\(move.from.rank + 1)" }
    return move.from.name
  }

  // MARK: Draws

  /// Whether `side` could not checkmate with any help. The same rule as on Lichess.
  public func hasInsufficientMaterial(_ side: Side) -> Bool {
    let own = squares(of: side)
    if own.intersects(pawns | rooks | queens) { return false }
    if own.intersects(knights) {
      return own.count <= 2 && (squares(of: side.opposite) - kings - queens).isEmpty
    }
    if own.intersects(bishops) {
      let sameColor =
        !bishops.intersects(.darkSquares) || !bishops.intersects(.lightSquares)
      return sameColor && pawns.isEmpty && knights.isEmpty
    }
    return true
  }

  public var isInsufficientMaterial: Bool { Side.allCases.allSatisfy(hasInsufficientMaterial) }

  /// The en passant square, but only if a pawn may really capture there.
  var legalEnPassant: Square? {
    guard let enPassant else { return nil }
    let capturers = Attacks.pawn(turn.opposite, enPassant) & pawns & squares(of: turn)
    return capturers.contains { leavesKingSafe(.pawn, $0, enPassant) } ? enPassant : nil
  }

  /// Whether this counts as the same position for a draw by repetition.
  func repeats(_ other: Position) -> Bool {
    white == other.white && black == other.black && turn == other.turn
      && pawns == other.pawns && knights == other.knights && bishops == other.bishops
      && rooks == other.rooks && queens == other.queens && kings == other.kings
      && castlingRooks == other.castlingRooks && legalEnPassant == other.legalEnPassant
  }
}
