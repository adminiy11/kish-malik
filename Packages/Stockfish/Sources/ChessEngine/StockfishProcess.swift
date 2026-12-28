import CStockfish
import Foundation

extension ChessEngine {
  /// Stockfish, running on the device itself.
  public static func stockfish() -> ChessEngine {
    ChessEngine { try await StockfishProcess.start() }
  }
}

/// The engine keeps its state in global variables, so only one can run at a time.
final class StockfishProcess: EngineProcess {
  let output: AsyncStream<String>

  /// Ends when the engine has let go of its input and output.
  private let ended: AsyncStream<Void>

  static func start() async throws -> StockfishProcess {
    // An engine that was asked to stop may need a moment to do so.
    for _ in 0..<100 {
      switch stockfish_light_init() {
      case 0: return try await launch()
      case SF_INIT_ALREADY_RUNNING, SF_INIT_READER_RUNNING:
        try await Task.sleep(for: .milliseconds(50))
      default: throw EngineError.cannotStart(lastError)
      }
    }
    throw EngineError.cannotStart(lastError)
  }

  private static func launch() async throws -> StockfishProcess {
    let process = StockfishProcess()
    // The engine ignores commands until its loop begins, which takes milliseconds.
    for _ in 0..<500 {
      switch stockfish_light_phase() {
      case SF_PHASE_UCI_LOOP:
        process.send("uci")
        return process
      case SF_PHASE_FAILED, SF_PHASE_EXITED: throw EngineError.cannotStart(lastError)
      default: try await Task.sleep(for: .milliseconds(10))
      }
    }
    process.send("quit")
    throw EngineError.timedOut
  }

  private init() {
    let (output, lines) = AsyncStream.makeStream(of: String.self)
    let (ended, end) = AsyncStream.makeStream(of: Void.self)
    self.output = output
    self.ended = ended

    let engine = Thread { _ = stockfish_light_main() }
    engine.name = "Stockfish"
    // The default for a thread other than the main one is only 512 KB.
    engine.stackSize = 2 << 20
    engine.qualityOfService = .userInitiated

    let reader = Thread {
      var rest: [UInt8] = []
      while let chunk = stockfish_light_stdout_read() {
        rest += UnsafeRawBufferPointer(start: chunk, count: strlen(chunk))
        while let i = rest.firstIndex(of: UInt8(ascii: "\n")) {
          lines.yield(String(decoding: rest[..<i], as: UTF8.self))
          rest.removeSubrange(...i)
        }
      }
      lines.finish()
      end.finish()
    }
    reader.name = "Stockfish output"
    reader.qualityOfService = .userInitiated
    engine.start()
    reader.start()
  }

  func send(_ command: String) {
    var text = Array("\(command)\n".utf8CString)
    _ = stockfish_light_stdin_write(&text)
  }

  func close() async {
    send("quit")
    // Gives up on an engine that does not stop.
    await withTaskGroup(of: Void.self) { group in
      group.addTask { for await _ in self.ended {} }
      group.addTask { try? await Task.sleep(for: .seconds(5)) }
      await group.next()
      group.cancelAll()
    }
  }

  private static var lastError: String {
    var buffer = [CChar](repeating: 0, count: 512)
    let count = stockfish_light_last_error(&buffer, 512)
    return String(decoding: buffer.prefix(Int(count)).map(UInt8.init(bitPattern:)), as: UTF8.self)
  }
}
