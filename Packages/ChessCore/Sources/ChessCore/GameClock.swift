/// How much time each player gets, and how much is added after each move.
public enum TimeControl: String, CaseIterable, Hashable, Sendable {
  case none, one, threePlusTwo, five, ten, fifteenPlusTen, thirty

  public var minutes: Int {
    switch self {
    case .none: 0
    case .one: 1
    case .threePlusTwo: 3
    case .five: 5
    case .ten: 10
    case .fifteenPlusTen: 15
    case .thirty: 30
    }
  }

  /// Seconds.
  public var increment: Int {
    switch self {
    case .threePlusTwo: 2
    case .fifteenPlusTen: 10
    default: 0
    }
  }
}

/// A chess clock. Only one side's time runs at once.
public struct GameClock: Hashable, Sendable {
  public typealias Instant = ContinuousClock.Instant

  public let control: TimeControl
  private var white: Duration
  private var black: Duration
  private var startedAt: Instant?
  public private(set) var running: Side?

  public init(_ control: TimeControl) {
    let time = Duration.seconds(control.minutes * 60)
    self.init(control, white: time, black: time)
  }

  init(_ control: TimeControl, white: Duration, black: Duration) {
    self.control = control
    self.white = white
    self.black = black
  }

  private subscript(side: Side) -> Duration {
    get { side == .white ? white : black }
    set { if side == .white { white = newValue } else { black = newValue } }
  }

  public func left(_ side: Side, at now: Instant = .now) -> Duration {
    guard side == running, let startedAt else { return self[side] }
    return max(.zero, self[side] - (now - startedAt))
  }

  /// Runs the time of `side`, or stops the clock if it is nil.
  public mutating func run(_ side: Side?, at now: Instant = .now) {
    if side == running { return }
    if let running { self[running] = left(running, at: now) }
    running = side
    startedAt = side == nil ? nil : now
  }

  public mutating func addIncrement(_ side: Side) {
    self[side] += .seconds(control.increment)
  }
}
