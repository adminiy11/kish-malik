import ChessCore
import ChessEngine
import Observation

/// Goes over a finished match, and finds where a better move was missed.
@Observable final class ReviewModel {
  let match: Match
  @ObservationIgnored private let engine: ChessEngine

  private(set) var ply: Int
  private(set) var reviewed: [ReviewedMove] = []
  private(set) var hasFailed = false

  init(match: Match, engine: ChessEngine) {
    self.match = match
    self.engine = engine
    ply = match.game.ply
  }

  var game: Game { match.game }
  var orientation: Side { match.setup.opponent == nil ? .white : match.setup.playerSide }
  var isDone: Bool { reviewed.count == game.ply }

  /// The verdict on the move shown, once it is known.
  var shown: ReviewedMove? { ply > 0 && ply <= reviewed.count ? reviewed[ply - 1] : nil }

  func show(_ ply: Int) { self.ply = min(max(ply, 0), game.ply) }

  /// Runs until the review is done or its task is cancelled. Goes on where it
  /// was, by starting over only if there is something left to do.
  func run() async {
    if isDone { return }
    reviewed = []
    hasFailed = false
    do {
      for try await move in engine.review(game) { reviewed.append(move) }
    } catch {
      if !Task.isCancelled { hasFailed = true }
    }
  }

  /// Whether the move at `index` was made by a person, whose mistakes count.
  private func isOwn(_ index: Int) -> Bool {
    match.setup.opponent == nil || (index % 2 == 0) == (match.setup.playerSide == .white)
  }

  func judgment(at index: Int) -> Judgment? {
    index < reviewed.count && isOwn(index) ? reviewed[index].judgment : nil
  }

  func count(_ judgment: Judgment) -> Int {
    reviewed.indices.count { self.judgment(at: $0) == judgment }
  }

  /// The positions after each error.
  private var errors: [Int] {
    reviewed.indices.filter { (judgment(at: $0) ?? .best) >= .inaccuracy }.map { $0 + 1 }
  }

  var hasErrors: Bool { !errors.isEmpty }

  /// Goes to the next error after the move shown, or back to the first one.
  func showNextError() {
    let errors = errors
    if let next = errors.first(where: { $0 > ply }) ?? errors.first { ply = next }
  }
}
