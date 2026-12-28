public enum Side: String, Codable, CaseIterable, Hashable, Sendable {
  case white, black

  public var opposite: Side { self == .white ? .black : .white }
}

public enum Role: String, CaseIterable, Hashable, Sendable {
  case pawn, knight, bishop, rook, queen, king

  /// The letter in chess notation, in upper case.
  public var letter: Character {
    switch self {
    case .pawn: "P"
    case .knight: "N"
    case .bishop: "B"
    case .rook: "R"
    case .queen: "Q"
    case .king: "K"
    }
  }

  public init?(letter: Character) {
    let upper = Character(letter.uppercased())
    guard let role = Role.allCases.first(where: { $0.letter == upper }) else { return nil }
    self = role
  }

  /// What the piece is usually said to be worth, in pawns.
  public var value: Int {
    switch self {
    case .pawn: 1
    case .knight, .bishop: 3
    case .rook: 5
    case .queen: 9
    case .king: 0
    }
  }

  /// The pieces that a pawn can become, in the order to offer them.
  public static let promotions: [Role] = [.queen, .rook, .bishop, .knight]
}

public struct Piece: Hashable, Sendable {
  public let side: Side
  public let role: Role

  public init(_ side: Side, _ role: Role) {
    self.side = side
    self.role = role
  }
}
