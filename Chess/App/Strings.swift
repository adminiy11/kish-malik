import ChessCore
import ChessEngine
import Foundation

/// Text that depends on the game. The rest comes straight from the catalog.
extension String {
  private static func named(_ key: String, _ name: String) -> String {
    Bundle.main.localizedString(forKey: "\(key).\(name)", value: nil, table: nil)
  }

  static func name(of piece: Piece) -> String {
    named("pieceName", piece.side.rawValue + piece.role.rawValue.capitalized)
  }

  /// The level of an opponent, such as Beginner.
  static func name(of opponent: Opponent) -> String { named("opponentName", opponent.rawValue) }
  static func detail(of opponent: Opponent) -> String { named("opponentDetail", opponent.rawValue) }

  static func name(of theme: PuzzleTheme) -> String { named("themeName", theme.rawValue) }
  static func detail(of theme: PuzzleTheme) -> String { named("themeDetail", theme.rawValue) }

  static func name(of judgment: Judgment) -> String { named("judgment", "\(judgment)") }

  static func name(of side: Side) -> String {
    String(localized: side == .white ? .white : .black)
  }

  /// The computer and its level, where the level alone would not be clear.
  static func computer(_ opponent: Opponent) -> String {
    String(localized: .computerLevel(level: name(of: opponent)))
  }

  /// The name to show for the player of `side`.
  static func player(_ side: Side, in match: Match) -> String {
    guard let opponent = match.setup.opponent else { return name(of: side) }
    return side == match.setup.playerSide ? String(localized: .you) : computer(opponent)
  }

  /// The name that the player has chosen, or one that fits everyone.
  static func playerName(_ store: AppStore) -> String {
    store.playerName ?? String(localized: .player)
  }

  static func name(of time: TimeControl) -> String {
    if time == .none { return String(localized: .noTime) }
    let minutes =
      time.increment > 0 ? "\(time.minutes)+\(time.increment)".isolated : "\(time.minutes)"
    return String(localized: .minutes(minutes: minutes))
  }

  /// Who won a finished match.
  static func result(of match: Match) -> String {
    let text: LocalizedStringResource =
      switch (match.outcome, match.game.result?.winner) {
      case (.won, _): .youWin
      case (.lost, _): .youLose
      case (nil, .white): .whiteWins
      case (nil, .black): .blackWins
      case (.drawn, _), (nil, nil): .draw
      }
    return String(localized: text)
  }

  static func reason(of end: GameEnd) -> String {
    let text: LocalizedStringResource =
      switch end {
      case .checkmate: .byCheckmate
      case .resignation: .byResignation
      case .stalemate: .byStalemate
      case .insufficientMaterial: .byInsufficientMaterial
      case .repetition: .byRepetition
      case .moveRule: .byMoveRule
      case .agreement: .byAgreement
      case .timeout: .byTimeout
      }
    return String(localized: text)
  }

  static func moveCount(_ count: Int) -> String {
    var text = LocalizedStringResource.moveCount(count: count)
    text.locale = .app
    return String(localized: text)
  }

  /// Keeps a move such as Nf3+ in order inside a line of Arabic.
  var isolated: String { "\u{2066}\(self)\u{2069}" }
}

extension [String] {
  /// For descriptions that are read out, and for details on one line.
  var asList: String {
    let isArabic = Locale.app.language.languageCode == .arabic
    return filter { !$0.isEmpty }.joined(separator: isArabic ? "، " : ", ")
  }
}

extension Locale {
  /// The language of the app, with the digits 0 to 9 also in Arabic, as in chess
  /// notation.
  static let app: Locale = {
    var parts = Locale.Components(locale: .current)
    parts.numberingSystem = .init("latn")
    return Locale(components: parts)
  }()
}
