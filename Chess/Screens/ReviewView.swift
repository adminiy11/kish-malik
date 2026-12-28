import ChessCore
import ChessEngine
import SwiftUI

/// Goes over a finished match, and shows where a better move was missed.
struct ReviewView: View {
  @Environment(AppStore.self) private var store
  @State private var model: ReviewModel
  @State private var attempt = 0

  init(match: Match, engine: ChessEngine) {
    _model = State(initialValue: ReviewModel(match: match, engine: engine))
  }

  var body: some View {
    GameLayout {
      GameBoard(
        BoardContent(
          position: model.game.position(at: model.ply),
          lastMove: model.game.lastMove(at: model.ply),
          orientation: model.orientation,
          showsCoordinates: store.showsCoordinates,
          arrow: missed.map { .init(move: $0.best, color: .hint) }))
    } above: {
      verdict
    } below: {
      moves
      summary
    } beside: {
      verdict
      moves
      summary
    }
    .navigationTitle(Text(.reviewTitle))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .modifier(SoundsReady())
    .onChange(of: model.ply) { store.playStep(in: model.game, from: $0, to: $1) }
    .task(id: attempt) { await model.run() }
  }

  /// The verdict on the move shown, if a better one was missed.
  private var missed: ReviewedMove? {
    model.shown.flatMap { $0.judgment >= .inaccuracy ? $0 : nil }
  }

  private var verdict: some View {
    var title = String.result(of: model.match)
    var color: Color?
    if let shown = model.shown {
      let san = model.game.moves[model.ply - 1].san.isolated
      title = "\(san) \(String.name(of: shown.judgment))"
      color = shown.judgment.color
    }
    let best = missed.map { String(localized: .bestWas(move: $0.bestSan.isolated)) }
    return StatusView(title: title, detail: best, color: color ?? .ink)
  }

  private var moves: some View {
    MoveStrip(game: model.game, ply: model.ply) {
      model.show($0)
    } color: {
      model.judgment(at: $0)?.color
    }
  }

  private var summary: some View {
    VStack(spacing: 12) {
      CountsRow(counts: [
        .init(count: model.count(.blunder), label: .blunders, color: .blunder),
        .init(count: model.count(.mistake), label: .mistakes, color: .mistake),
        .init(count: model.count(.inaccuracy), label: .inaccuracies, color: .inaccuracy),
      ])
      .padding(12)
      .background(Color.card, in: .rect(cornerRadius: 24))
      // The button is always there, so that nothing moves when the review is done.
      ZStack {
        Button {
          model.showNextError()
        } label: {
          Text(.nextError)
        }
        .mainButton()
        .disabled(!model.hasErrors)
        .opacity(model.isDone ? 1 : 0)
        .accessibilityHidden(!model.isDone)
        if model.hasFailed {
          HStack {
            Text(.reviewFailed)
            Spacer()
            Button(.tryAgain) { attempt += 1 }.prominent()
          }
        } else if !model.isDone {
          ProgressView(value: Double(model.reviewed.count), total: Double(model.game.ply)) {
            Text(.reviewProgress(done: "\(model.reviewed.count)", total: "\(model.game.ply)"))
              .font(.app(.subheadline))
          }
        }
      }
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 8)
  }
}

extension Judgment {
  /// The colour for text about a move, or nil for moves that need no attention.
  var color: Color? {
    switch self {
    case .blunder: .blunder
    case .mistake: .mistake
    case .inaccuracy: .inaccuracy
    case .best, .good: nil
    }
  }
}
