/// A square of the board. a1 is 0, b1 is 1 and h8 is 63.
public struct Square: Hashable, Sendable, Comparable {
  public let index: Int

  public init(_ index: Int) {
    precondition((0..<64).contains(index))
    self.index = index
  }

  public init(file: Int, rank: Int) {
    self.init(rank * 8 + file)
  }

  /// Reads a name such as "e4".
  public init?(_ name: some StringProtocol) {
    let bytes = Array(name.utf8)
    guard bytes.count == 2, (97...104).contains(bytes[0]), (49...56).contains(bytes[1]) else {
      return nil
    }
    self.init(file: Int(bytes[0]) - 97, rank: Int(bytes[1]) - 49)
  }

  /// From 0 for the a-file to 7 for the h-file.
  public var file: Int { index & 7 }

  /// From 0 for the first rank to 7 for the eighth.
  public var rank: Int { index >> 3 }

  public var fileName: String { String(UnicodeScalar(UInt8(97 + file))) }
  public var name: String { "\(fileName)\(rank + 1)" }

  public static func < (a: Square, b: Square) -> Bool { a.index < b.index }

  public static let all = (0..<64).map { Square($0) }
}

/// A set of squares, one bit for each.
public struct SquareSet: Hashable, Sendable {
  public var bits: UInt64

  public init(bits: UInt64 = 0) { self.bits = bits }
  init(_ square: Square) { bits = 1 << UInt64(square.index) }

  public static let empty = SquareSet()
  static let backRanks = SquareSet(bits: 0xFF00_0000_0000_00FF)
  static let darkSquares = SquareSet(bits: 0xAA55_AA55_AA55_AA55)
  static let lightSquares = SquareSet(bits: 0x55AA_55AA_55AA_55AA)

  public var isEmpty: Bool { bits == 0 }
  public var count: Int { bits.nonzeroBitCount }
  public var first: Square? { bits == 0 ? nil : Square(bits.trailingZeroBitCount) }

  public func contains(_ square: Square) -> Bool { bits >> UInt64(square.index) & 1 == 1 }
  func intersects(_ other: SquareSet) -> Bool { bits & other.bits != 0 }

  mutating func insert(_ square: Square) { bits |= 1 << UInt64(square.index) }
  mutating func remove(_ square: Square) { bits &= ~(1 << UInt64(square.index)) }

  static func | (a: SquareSet, b: SquareSet) -> SquareSet { SquareSet(bits: a.bits | b.bits) }
  static func & (a: SquareSet, b: SquareSet) -> SquareSet { SquareSet(bits: a.bits & b.bits) }
  static func - (a: SquareSet, b: SquareSet) -> SquareSet { SquareSet(bits: a.bits & ~b.bits) }
}

extension SquareSet: Sequence {
  public struct Iterator: IteratorProtocol {
    var bits: UInt64

    public mutating func next() -> Square? {
      guard bits != 0 else { return nil }
      defer { bits &= bits - 1 }
      return Square(bits.trailingZeroBitCount)
    }
  }

  public func makeIterator() -> Iterator { Iterator(bits: bits) }
}
