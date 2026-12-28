import ChessCore
import Foundation
import Observation

/// The puzzle on the screen: what the player tries and how the opponent answers.
@Observable final class PuzzleModel {
  enum Phase: Equatable {
    /// The opponent is about to move.
    case waiting
    case playing
    /// A wrong move is on the board, until `retry`.
    case wrong
    case solved
    case showingSolution, solutionShown
  }

  enum Verdict { case right, wrong, solved }

  enum Hint: Equatable {
    case piece(Square)
    case move(Move)
  }

  let puzzle: Puzzle

  /// Whether this counts for the player's rating. Practice by theme doesn't.
  let isRated: Bool

  private(set) var phase = Phase.waiting
  private(set) var position: Position
  private(set) var lastMove: Move?
  private(set) var hint: Hint?

  /// The last move in chess notation, also a wrong one.
  private(set) var lastSan: String?

  /// Whether the last thing the player did was a right move, with more to come.
  private(set) var goesOnWell = false
  private(set) var lastEvent: GameModel.Event?

  /// Whether there was no wrong move and no help so far.
  private(set) var isUnaided = true

  /// Whether the player had never tried this puzzle before.
  private let isNew: Bool

  /// What this attempt did to the player's rating, if it counted.
  private(set) var ratingChange: Int?

  /// The next move of the opponent, or the rest of the solution.
  @ObservationIgnored private(set) var reply: Task<Void, Never>?
  @ObservationIgnored private let store: PuzzleStore
  @ObservationIgnored private let pause: Duration

  /// Plays the sounds, and knows the shape of the board. Its game is left alone.
  @ObservationIgnored private let sounds: AppStore?
  @ObservationIgnored private var isOnScreen = false

  /// The moves of the solution played so far, and where they led.
  @ObservationIgnored private var step = 0
  @ObservationIgnored private var line: Position
  @ObservationIgnored private var lineSan: String?

  init(
    _ puzzle: Puzzle, store: PuzzleStore, isRated: Bool, sounds: AppStore? = nil,
    pause: Duration = .milliseconds(500)
  ) {
    self.puzzle = puzzle
    self.store = store
    self.isRated = isRated
    self.sounds = sounds
    self.pause = pause
    isNew = !store.progress.attempted.contains(puzzle.id)
    position = puzzle.start
    line = puzzle.start
  }

  var orientation: Side { puzzle.playerSide }
  var canMove: Bool { phase == .playing }
  var isSolvedAtOnce: Bool { phase == .solved && isUnaided && isNew }

  /// Whether nothing is left to find.
  var isOver: Bool { [.solved, .showingSolution, .solutionShown].contains(phase) }

  /// Where the player wrongly moved to.
  var wrongSquare: Square? { phase == .wrong ? lastMove?.to : nil }

  // MARK: What the player does

  /// Call when the puzzle comes to the screen. The opponent makes the first move.
  func start() {
    isOnScreen = true
    if step == 0, reply == nil { letOpponentPlay() }
  }

  /// Call when the puzzle leaves the screen. What is still to come makes no sound.
  func leave() { isOnScreen = false }

  /// Plays a move. Returns nil if it isn't allowed now.
  @discardableResult
  func move(_ move: Move, _ arrival: Arrival = .slides) -> Verdict? {
    guard canMove, line.isLegal(move) else { return nil }
    let played = line.play(move)
    let move = played.move
    let next = played.after
    hint = nil
    goesOnWell = false
    // Nothing is better than a checkmate, even if it is not the one we know.
    if next.isCheckmate || (move == puzzle.moves[step] && step == puzzle.moves.count - 1) {
      show(played)
      phase = .solved
      finish(.end, .win, after: played, arrival)
      if isUnaided { ratingChange = store.record(puzzle, isSolved: true, isRated: isRated) }
      return .solved
    }
    if move == puzzle.moves[step] {
      playNext(arrival)
      goesOnWell = true
      letOpponentPlay()
      return .right
    }
    show(played)
    phase = .wrong
    finish(.warning, .warning, after: played, arrival)
    fail()
    return .wrong
  }

  /// Takes back a wrong move.
  func retry() {
    guard phase == .wrong else { return }
    if let lastMove { play(.move, volume: 0.4, after: landing(of: lastMove)) }
    returnToLine()
    phase = .playing
  }

  /// Shows which piece to move, and the second time where to. A wrong move is
  /// taken back first.
  func showHint() {
    retry()
    guard canMove else { return }
    let move = puzzle.moves[step]
    hint = hint == nil ? .piece(move.from) : .move(move)
    fail()
  }

  /// Plays the rest of the solution.
  func showSolution() {
    guard [.waiting, .playing, .wrong].contains(phase) else { return }
    reply?.cancel()
    fail()
    hint = nil
    goesOnWell = false
    returnToLine()
    phase = .showingSolution
    reply = Task {
      while step < puzzle.moves.count {
        try? await Task.sleep(for: pause)
        playNext()
      }
      phase = .solutionShown
    }
  }

  // MARK: Following the solution

  private func letOpponentPlay() {
    phase = .waiting
    reply = Task {
      try? await Task.sleep(for: pause)
      if Task.isCancelled { return }
      playNext()
      phase = .playing
    }
  }

  private func playNext(_ arrival: Arrival = .slides) {
    let played = line.play(puzzle.moves[step])
    line = played.after
    lineSan = played.san
    step += 1
    returnToLine()
    lastEvent = .init(kind: played.captured == nil ? .move : .capture)
    play(Sound(played), after: landing(of: played.move, arrival))
  }

  private func show(_ played: PlayedMove) {
    position = played.after
    lastMove = played.move
    lastSan = played.san
  }

  private func returnToLine() {
    position = line
    lastMove = step == 0 ? nil : puzzle.moves[step - 1]
    lastSan = lineSan
  }

  // MARK: What is heard and felt

  /// The move, and then what it means.
  private func finish(
    _ kind: GameModel.Event.Kind, _ sound: Sound, after played: PlayedMove, _ arrival: Arrival
  ) {
    lastEvent = .init(kind: kind)
    let landing = landing(of: played.move, arrival)
    play(.knock(of: played), after: landing)
    play(sound, after: landing + .milliseconds(200))
  }

  private func landing(of move: Move, _ arrival: Arrival = .slides) -> Duration {
    sounds?.boardShape.landing(of: move, arrival) ?? .zero
  }

  private func play(_ sound: Sound, volume: Float = 1, after delay: Duration) {
    if isOnScreen { sounds?.play(sound, volume: volume, after: delay) }
  }

  /// The attempt has failed from the first mistake on, even if the player leaves.
  private func fail() {
    guard isUnaided else { return }
    isUnaided = false
    ratingChange = store.record(puzzle, isSolved: false, isRated: isRated)
  }
}
