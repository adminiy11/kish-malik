import ChessCore
import Foundation
import Testing

@testable import Chess

@MainActor private func match(
  _ opponent: Opponent?, _ outcome: PlayerOutcome?, side: Side = .white
) -> Match {
  var match = Match(MatchSetup(opponent: opponent, playerSide: side))
  match.game.play(Move(uci: "e2e4")!)
  switch outcome {
  case .won: match.game.resign(side.opposite)
  case .drawn: match.game.agreeDraw()
  case .lost: match.game.resign(side)
  case nil: break
  }
  return match
}

@MainActor @Suite struct StatisticsTests {
  @Test func nothingWithoutMatches() {
    let statistics = Statistics([])
    #expect(statistics.overall.total == 0)
    #expect(statistics.overall.winPercentage == 0)
    #expect(statistics.opponents.isEmpty)
  }

  @Test func countsEachOpponentThatWasPlayed() {
    let statistics = Statistics([
      match(.noura, .won), match(.salem, .won, side: .black), match(.noura, .lost),
      match(.noura, .drawn),
    ])
    #expect(statistics.overall == Tally([.won, .won, .drawn, .lost]))
    #expect(statistics.opponents.map(\.opponent) == [.salem, .noura])
    #expect(statistics.opponents.map(\.tally.winPercentage) == [100, 33])
  }

  @Test func leavesOutTwoPeopleAndOpenMatches() {
    let statistics = Statistics([match(nil, .won), match(.fahd, nil)])
    #expect(statistics.overall.total == 0)
    #expect(statistics.opponents.isEmpty)
  }

  @Test(arguments: [
    (0, 5, 0), (5, 0, 100), (2, 1, 67), (1, 2, 33), (1, 1, 50), (299, 1, 99), (1, 299, 1),
  ])
  func percentages(won: Int, lost: Int, expected: Int) {
    let outcomes =
      Array(repeating: PlayerOutcome.won, count: won) + Array(repeating: .lost, count: lost)
    #expect(Tally(outcomes).winPercentage == expected)
  }
}

@MainActor @Suite struct PlayerNameTests {
  private let defaults = emptyDefaults()

  @Test(
    arguments: [
      ("  سارة  ", "سارة"), ("Sara\nAli", "Sara Ali"), ("a   b", "a b"), ("", nil), (" \n\t ", nil),
      ("\u{200B}\u{200F}", nil),
      ("abcdefghijklmnopqrstuvwxyz", "abcdefghijklmnopqrstuvwx"),
      ("abcdefghijklmnopqrstuvw xyz", "abcdefghijklmnopqrstuvw"),
    ] as [(String, String?)])
  func isCleaned(name: String, expected: String?) {
    #expect(AppStore.cleanName(name) == expected)
  }

  @Test func isKeptAndCanBeRemoved() {
    let store = AppStore(defaults: defaults)
    #expect(store.playerName == nil)
    store.rename(" سارة ")
    #expect(AppStore(defaults: defaults).playerName == "سارة")
    #expect(String.playerName(store) == "سارة")
    store.rename("  ")
    #expect(AppStore(defaults: defaults).playerName == nil)
    #expect(String.playerName(store) == String(localized: .player))
  }
}

@MainActor @Suite struct SavedDataTests {
  /// As the first versions wrote it, before there was a name or a theme page.
  @Test func oldDataStillLoads() {
    let defaults = emptyDefaults()
    defaults.set(
      #"{"side":"white","started":1798000000000,"opponent":"master","moves":["d2d4","d7d5"],"time":"none"}"#,
      forKey: "game")
    defaults.set(
      [
        #"{"side":"white","started":1766000000000,"decision":"blackOutOfTime","moves":["a2a4","b7b5"],"time":"five","clock":{"black":0,"white":99798}}"#,
        #"{"moves":["f2f3","e7e5","g2g4","d8h4"],"opponent":"salem"}"#,
      ], forKey: "history")
    defaults.set("solid", forKey: "boardShape")
    defaults.set("damascus", forKey: "board3DStyle")
    defaults.set("black", forKey: "boardStyle")
    defaults.set(true, forKey: "warnMistakes")
    let store = AppStore(defaults: defaults)
    #expect(store.matchInProgress?.game.moves.map(\.san) == ["d4", "d5"])
    #expect(store.matchInProgress?.setup.opponent == .master)
    #expect(store.history.count == 2)
    #expect(Statistics(store.history).overall == Tally([.lost]))
    #expect(store.boardShape == .solid)
    #expect(store.board3DStyle == .damascus)
    #expect(store.boardStyle == .black)
    #expect(store.warnsAboutBlunders)
    #expect(store.playerName == nil)
  }

  /// The computer once had names. Games from then show its level.
  @Test func oldGamesShowTheLevel() throws {
    let levels = [
      "salem": "مبتدئ", "layla": "هاوٍ", "noura": "متوسط", "fahd": "جيد", "rashid": "قوي",
      "master": "خبير",
    ]
    let arabic = try #require(
      Bundle.main.path(forResource: "ar", ofType: "lproj").flatMap(Bundle.init(path:)))
    #expect(Opponent.allCases.map(\.rawValue).sorted() == levels.keys.sorted())
    for (id, level) in levels {
      let defaults = emptyDefaults()
      defaults.set(
        #"{"side":"black","started":1766000000000,"opponent":"\#(id)","moves":["e2e4"],"time":"none"}"#,
        forKey: "game")
      defaults.set(
        [#"{"moves":["f2f3","e7e5","g2g4","d8h4"],"opponent":"\#(id)"}"#], forKey: "history")
      let store = AppStore(defaults: defaults)
      let match = try #require(store.matchInProgress)
      let opponent = try #require(match.setup.opponent)
      #expect(store.history.first?.setup.opponent == opponent)
      #expect(arabic.localizedString(forKey: "opponentName.\(id)", value: nil, table: nil) == level)
      // In the language of the test.
      #expect(String.player(.white, in: match) == .computer(opponent))
      #expect(String.computer(opponent).contains(String.name(of: opponent)))
      #expect(!String.name(of: opponent).contains("opponentName"))
      #expect(String.player(.black, in: match) == String(localized: .you))
    }
  }
}

@MainActor @Suite struct SupportTests {
  @Test func theMailIsReadyToWrite() throws {
    let link = try #require(
      Support.mailLink(
        to: "help+chess@example.com", subject: "أبلغ عن مشكلة & 1+1=2?",
        details: ["شطرنج 1.0 (1)", "iOS 18.0", "iPhone18,1"]))
    #expect(link.absoluteString.hasPrefix("mailto:help%2Bchess@example.com?subject="))
    #expect(!link.absoluteString.contains("+"))
    #expect(!link.absoluteString.contains(" "))
    let parts = try #require(URLComponents(url: link, resolvingAgainstBaseURL: false))
    let items = try #require(parts.queryItems)
    #expect(items.map(\.name) == ["subject", "body"])
    #expect(items[0].value == "أبلغ عن مشكلة & 1+1=2?")
    #expect(items[1].value == "\r\n\r\n\r\nشطرنج 1.0 (1)\r\niOS 18.0\r\niPhone18,1")
  }

  /// Each row of the page, in both languages.
  @Test(arguments: ["reportProblem", "suggestIdea", "askQuestion"], ["ar", "en"])
  func eachTopicWritesToTheRightAddress(topic: String, language: String) throws {
    let texts = try #require(
      Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)))
    let subject = texts.localizedString(forKey: topic, value: nil, table: nil)
    #expect(subject != topic)
    let link = try #require(
      Support.mailLink(to: Support.email, subject: subject, details: Support.details))
    #expect(link.absoluteString.hasPrefix("mailto:x2011xp@gmail.com?subject="))
    #expect(link.absoluteString.utf8.allSatisfy { $0 > 32 && $0 < 127 })
    let items = try #require(URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems)
    #expect(items.first?.value == subject)
    #expect(items.last?.value?.hasSuffix(Support.details.joined(separator: "\r\n")) == true)
  }

  @Test(arguments: [("ar", "privacy"), ("en", "privacy-en"), ("en-GB", "privacy-en")])
  func eachLanguageHasItsPrivacyPolicy(language: String, page: String) {
    let link = Support.privacyPolicy(in: Locale.Language(identifier: language))
    #expect(link.absoluteString == "https://kishmalik.pages.dev/\(page)")
  }

  @Test func theDetailsAreKnown() {
    #expect(Support.details.count == 3)
    #expect(!Support.details.joined().contains("?"))
  }
}
