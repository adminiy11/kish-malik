import AVFoundation
import ChessCore
import ChessEngine
import FakeEngine
import Foundation
import Testing
import os

@testable import Chess

/// Writes down what it is asked to play.
nonisolated final class FakePlayer: SoundPlayer {
  struct Played: Equatable {
    let sound: Sound
    let volume: Float
    let delay: Duration
  }

  private let list = OSAllocatedUnfairLock(initialState: [Played]())
  var played: [Played] { list.withLock { $0 } }
  var sounds: [Sound] { played.map(\.sound) }

  func clear() { list.withLock { $0 = [] } }
  func prepare(for user: UUID) {}
  func rest(_ user: UUID) {}
  func play(_ sound: Sound, volume: Float, after delay: Duration) {
    list.withLock { $0.append(Played(sound: sound, volume: volume, delay: delay)) }
  }
}

@MainActor @Suite struct SoundTests {
  private let player = FakePlayer()
  private let store: AppStore

  init() {
    let name = "test.\(UUID().uuidString)"
    store = AppStore(defaults: UserDefaults(suiteName: name)!, sounds: player)
  }

  private func start(
    _ setup: MatchSetup = MatchSetup(), engine: ChessEngine = ChessEngine { FakeEngine() }
  ) -> GameModel {
    store.startMatch(setup)
    let model = GameModel(match: store.match!, store: store, engine: engine)
    model.resume()
    return model
  }

  private func play(_ moves: String, _ model: GameModel) {
    for uci in moves.split(separator: " ") { #expect(model.move(Move(uci: String(uci))!)) }
  }

  /// Waits for something that another task does.
  private func wait(for sound: Sound, sourceLocation: SourceLocation = #_sourceLocation)
    async throws
  {
    for _ in 0..<500 {
      if player.sounds.contains(sound) { return }
      try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Never heard \(sound)", sourceLocation: sourceLocation)
  }

  // MARK: Moves

  @Test(arguments: [
    ("e2e4", Sound.move),
    ("e2e4 d7d5 e4d5", .capture),
    ("e2e4 d7d5 e4e5 f7f5 e5f6", .capture),
    ("e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1", .castle),
    ("d2d4 d7d5 c1f4 c8f5 b1c3 b8c6 d1d2 d8d7 e1c1", .castle),
    ("e2e4 f7f5 d1h5", .check),
    // A capture with check, and a promotion that captures.
    ("e2e4 e7e5 f1c4 a7a6 c4f7", .check),
    ("a2a4 b7b5 a4b5 a7a6 b5a6 c8b7 a6b7 b8c6 b7a8q", .promote),
  ])
  func eachMoveHasOneSound(moves: String, sound: Sound) {
    let model = start()
    #expect(player.sounds == [.start])
    play(moves, model)
    #expect(player.sounds.count == model.game.ply + 1)
    #expect(player.sounds.last == sound)
  }

  @Test func aMoveIsHeardWhenThePieceLands() {
    let move = Move(uci: "a1a8")!
    for shape in BoardShape.allCases {
      let slides = shape.landing(of: move, .slides, reducesMotion: false)
      let dropped = shape.landing(of: move, .dropped, reducesMotion: false)
      #expect(slides > dropped && dropped > .zero)
      #expect(shape.landing(of: move, .placed, reducesMotion: false) == .zero)
      #expect(shape.landing(of: move, .slides, reducesMotion: true) < slides)
    }
    store.boardShape = .solid
    play("e2e4", start())
    #expect(player.played.last?.delay == BoardShape.solid.landing(of: Move(uci: "e2e4")!))
  }

  @Test func undoIsQuiet() {
    let model = start()
    play("e2e4 d7d5 e4d5", model)
    player.clear()
    model.undo()
    #expect(player.sounds == [.move])
    #expect(player.played[0].volume < 1)
  }

  // MARK: The end

  private static let mate = "f2f3 e7e5 g2g4 d8h4"

  @Test func theEndComesAfterTheMove() {
    let model = start()
    play(Self.mate, model)
    #expect(player.sounds.suffix(2) == [.move, .win])
    let last = player.played.suffix(2).map(\.delay)
    #expect(last[1] > last[0])
  }

  @Test func theEndIsHeardFromThePlayersSide() {
    func end(_ setup: MatchSetup, _ body: (inout Game) -> Void) -> Sound? {
      var match = Match(setup)
      match.game.play(Move(uci: "e2e4")!)
      body(&match.game)
      return .end(of: match)
    }
    let white = MatchSetup(opponent: .salem)
    let black = MatchSetup(opponent: .salem, playerSide: .black)
    #expect(end(white) { _ in } == nil)
    #expect(end(white) { $0.resign(.white) } == .lose)
    #expect(end(white) { $0.runOutOfTime(.black) } == .win)
    #expect(end(black) { $0.resign(.white) } == .win)
    #expect(end(black) { $0.resign(.black) } == .lose)
    #expect(end(white) { $0.agreeDraw() } == .draw)
    #expect(end(MatchSetup()) { $0.resign(.white) } == .win)
    #expect(end(MatchSetup()) { $0.agreeDraw() } == .draw)
  }

  @Test func resigningIsHeardWithoutAMove() async throws {
    let model = start()
    play("e2e4", model)
    try await Task.sleep(for: .milliseconds(600))
    player.clear()
    model.resign()
    #expect(player.played == [.init(sound: .win, volume: 1, delay: .zero)])
  }

  // MARK: Looking through a game

  @Test func steppingPlaysTheMovesButNotTheEnd() {
    let model = start()
    play(Self.mate, model)
    player.clear()
    model.show(3)
    model.show(4)
    model.show(4)
    model.show(99)
    #expect(player.sounds == [.move, .check])
  }

  // MARK: Warnings

  private func resume(_ json: String) throws -> GameModel {
    let match = try JSONDecoder().decode(Match.self, from: Data(json.utf8))
    let model = GameModel(match: match, store: store, engine: ChessEngine { FakeEngine() })
    model.resume()
    return model
  }

  @Test(arguments: [("five", 20_000), ("one", 10_000)])
  func shortTimeIsHeardOnce(time: String, short: Int) async throws {
    let model = try resume(
      #"{"moves":["e2e4"],"side":"white","time":"\#(time)","clock":{"white":50000,"black":\#(short + 150)}}"#)
    #expect(player.sounds == [])
    try await wait(for: .lowtime)
    #expect(model.match.clock!.left(.black).milliseconds <= short)
    model.pause()
    model.resume()
    try await Task.sleep(for: .milliseconds(100))
    #expect(player.sounds == [.lowtime])
  }

  @Test func theTimeOfTheComputerIsNotHeard() async throws {
    _ = try resume(
      #"{"moves":["e2e4"],"side":"white","opponent":"master","time":"five","clock":{"white":50000,"black":20050}}"#)
    try await Task.sleep(for: .milliseconds(300))
    #expect(!player.sounds.contains(.lowtime))
  }

  @Test func aBlunderIsHeardAfterTheMove() async throws {
    store.warnsAboutBlunders = true
    let engine = ChessEngine { FakeEngine(scores: ["e7e5": -50, "g8f6": -50]) }
    let model = start(MatchSetup(opponent: .master), engine: engine)
    for (move, ply) in [("e2e4", 2), ("d1h5", 4)] {
      play(move, model)
      for _ in 0..<500 where model.game.ply < ply { try await Task.sleep(for: .milliseconds(10)) }
    }
    play("h5h7", model)
    try await wait(for: .warning)
    #expect(player.sounds.suffix(2) == [.capture, .warning])
  }

  // MARK: The switch and the files

  @Test func theSwitchTurnsAllSoundsOff() {
    #expect(store.playsSounds)
    store.playsSounds = false
    play(Self.mate, start())
    #expect(player.sounds == [])
  }

  @Test(arguments: Sound.allCases) func everySoundCanBeRead(sound: Sound) throws {
    let buffer = try SoundEngine.buffer(sound)
    let samples = UnsafeBufferPointer(
      start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
    #expect((0.1...3).contains(Double(buffer.frameLength) / buffer.format.sampleRate))
    #expect((0.2...1).contains(samples.map(abs).max()!))
  }
}
