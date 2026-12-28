import ChessCore
import Foundation

/// One of the best continuations in a position.
public struct EngineLine: Hashable, Sendable {
  public let move: Move
  public let score: Score
}

/// What the engine may spend on a position.
public struct SearchLimit: Hashable, Sendable {
  public var depth: Int?
  public var moveTime: Duration?

  /// How many different moves to compare.
  public var lines = 1

  /// Makes the engine itself play at about this rating, instead of its best.
  public var elo: Int?

  public static func depth(_ depth: Int, moveTime: Duration? = nil, lines: Int = 1) -> SearchLimit {
    SearchLimit(depth: depth, moveTime: moveTime, lines: lines)
  }

  public static func time(_ time: Duration, elo: Int? = nil) -> SearchLimit {
    SearchLimit(moveTime: time, elo: elo)
  }
}

public struct EngineResult: Hashable, Sendable {
  /// Best first.
  public let lines: [EngineLine]

  /// The move that the engine chose to play.
  public let move: Move
}

public enum EngineError: Error, Equatable {
  case cannotStart(String)
  case stopped
  case timedOut
  case noMove
}

/// The text channel to a chess engine that speaks UCI.
public protocol EngineProcess: Sendable {
  /// The lines that the engine writes. Ends when the engine stops.
  var output: AsyncStream<String> { get }
  func send(_ command: String)
  func close() async
}

/// Asks a UCI engine about positions, one at a time.
public actor ChessEngine {
  private let start: @Sendable () async throws -> any EngineProcess
  private var starting: Task<any EngineProcess, any Error>?
  private var search: Search?
  private var isBusy = false
  private var queue: [CheckedContinuation<Void, Never>] = []

  /// How long to wait beyond the time that a search should take.
  private let patience: Duration

  private struct Search {
    var lines: [Int: EngineLine] = [:]
    var continuation: CheckedContinuation<Move, any Error>?
  }

  public init(
    patience: Duration = .seconds(10),
    start: @escaping @Sendable () async throws -> any EngineProcess
  ) {
    self.patience = patience
    self.start = start
  }

  /// Starts the engine early, so that the first question is answered sooner.
  public func warmUp() async throws { _ = try await process() }

  /// Looks for the best moves in `position`, which must have a legal move. Waits
  /// for earlier questions first. A cancelled task gets no answer, and stops the
  /// engine if it is already thinking about it.
  public func search(_ position: Position, _ limit: SearchLimit) async throws -> EngineResult {
    await takeTurn()
    defer { endTurn() }
    try Task.checkCancellation()
    let process = try await process()
    try Task.checkCancellation()

    search = Search()
    defer { search = nil }
    let timeout = Task { [patience] in
      try await Task.sleep(for: (limit.moveTime ?? .seconds(20)) + patience)
      self.finish(.failure(EngineError.timedOut))
    }
    defer { timeout.cancel() }
    do {
      let move = try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
          search?.continuation = continuation
          for command in Self.commands(position, limit) { process.send(command) }
        }
      } onCancel: {
        process.send("stop")
      }
      try Task.checkCancellation()
      let lines = search?.lines.sorted { $0.key < $1.key }.map(\.value) ?? []
      return EngineResult(lines: lines, move: move)
    } catch let error as EngineError where error != .noMove {
      // Allows another attempt with a new engine.
      starting = nil
      await process.close()
      throw error
    }
  }

  private static func commands(_ position: Position, _ limit: SearchLimit) -> [String] {
    var commands = [
      "setoption name MultiPV value \(limit.lines)",
      "setoption name UCI_LimitStrength value \(limit.elo != nil)",
    ]
    if let elo = limit.elo { commands.append("setoption name UCI_Elo value \(elo)") }
    commands.append("position fen \(position.fen)")
    var go = "go"
    if let depth = limit.depth { go += " depth \(depth)" }
    if let time = limit.moveTime { go += " movetime \(time.milliseconds)" }
    commands.append(go)
    return commands
  }

  // MARK: One question at a time

  private func takeTurn() async {
    if isBusy { return await withCheckedContinuation { queue.append($0) } }
    isBusy = true
  }

  private func endTurn() {
    if queue.isEmpty {
      isBusy = false
    } else {
      queue.removeFirst().resume()
    }
  }

  // MARK: The engine's side

  private func process() async throws -> any EngineProcess {
    if let starting { return try await starting.value }
    let task = Task { [start] in
      let process = try await start()
      self.listen(to: process)
      return process
    }
    starting = task
    do {
      return try await task.value
    } catch {
      if starting == task { starting = nil }
      throw error
    }
  }

  private func listen(to process: any EngineProcess) {
    Task {
      for await line in process.output { read(line) }
      starting = nil
      finish(.failure(EngineError.stopped))
    }
  }

  private func read(_ line: String) {
    let words = line.split(whereSeparator: \.isWhitespace)
    switch words.first {
    case "info":
      if let (rank, line) = Self.parseInfo(words) { search?.lines[rank] = line }
    case "bestmove":
      if words.count > 1, let move = Move(uci: words[1]) {
        finish(.success(move))
      } else {
        finish(.failure(EngineError.noMove))
      }
    default: break
    }
  }

  private func finish(_ result: Result<Move, any Error>) {
    search?.continuation?.resume(with: result)
    search?.continuation = nil
  }

  static func parseInfo(_ words: [Substring]) -> (rank: Int, line: EngineLine)? {
    func after(_ key: Substring, _ offset: Int = 1) -> Substring? {
      guard let i = words.firstIndex(of: key), i + offset < words.count else { return nil }
      return words[i + offset]
    }
    // A bound is a guess that the engine is about to correct.
    if words.contains("lowerbound") || words.contains("upperbound") { return nil }
    guard let move = after("pv").flatMap({ Move(uci: $0) }),
      let value = after("score", 2).flatMap({ Int($0) })
    else { return nil }
    let score: Score
    switch after("score") {
    case "mate": score = .mate(value)
    case "cp": score = .centipawns(value)
    default: return nil
    }
    let rank = after("multipv").flatMap { Int($0) } ?? 1
    return (rank, EngineLine(move: move, score: score))
  }
}
