import ChessCore
import Foundation

/// A sound of the app, and the name of its file.
nonisolated enum Sound: String, CaseIterable {
  case move, capture, castle, check, promote
  case start, win, lose, draw, warning, lowtime
}

nonisolated extension Sound {
  /// The one sound of a move that doesn't end the game.
  init(_ move: PlayedMove) {
    self =
      if move.after.isCheck {
        .check
      } else if move.move.promotion != nil {
        .promote
      } else {
        .knock(of: move)
      }
  }

  /// Only the pieces on the board, for a move that another sound follows.
  static func knock(of move: PlayedMove) -> Sound {
    if move.san.hasPrefix("O-O") { return .castle }
    return move.captured == nil ? .move : .capture
  }

  /// The end of a match, as the person who plays the computer sees it. Between
  /// two people, somebody has won. Nil while the match goes on.
  static func end(of match: Match) -> Sound? {
    guard let result = match.game.result else { return nil }
    if result.winner == nil { return .draw }
    return match.outcome == .lost ? .lose : .win
  }
}

/// Plays sounds, without making the caller wait.
nonisolated protocol SoundPlayer: Sendable {
  /// Gets ready to play at once, until `rest` is called with the same `user`.
  func prepare(for user: UUID)
  func rest(_ user: UUID)
  func play(_ sound: Sound, volume: Float, after delay: Duration)
}

nonisolated struct SilentPlayer: SoundPlayer {
  func prepare(for user: UUID) {}
  func rest(_ user: UUID) {}
  func play(_ sound: Sound, volume: Float, after delay: Duration) {}
}

extension AppStore {
  func play(_ sound: Sound, volume: Float = 1, after delay: Duration = .zero) {
    if playsSounds { sounds.play(sound, volume: volume, after: delay) }
  }

  /// For looking through a game: the sound of the move that is shown, also if it
  /// was the last one. Going back is just a piece set down.
  func playStep(in game: Game, from: Int, to: Int) {
    if from == to { return }
    let move = game.moves[max(from, to) - 1]
    play(to > from ? Sound(move) : .move, after: boardShape.landing(of: move.move))
  }
}
