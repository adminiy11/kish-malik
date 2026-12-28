import ChessCore
import SwiftUI

/// Puzzles to solve, one after the other.
struct PuzzleView: View {
  @Environment(AppStore.self) private var store
  @Environment(PuzzleStore.self) private var puzzles
  @State private var source: PuzzleSource
  /// Nil before the first puzzle, and when none is left.
  @State private var model: PuzzleModel?

  init(_ source: PuzzleSource) { _source = State(initialValue: source) }

  var body: some View {
    ZStack {
      if let model {
        PuzzleBoard(model: model, next: { open(source.next) })
      } else {
        Color.clear.appBackground()
        nothingLeft
      }
    }
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .modifier(SoundsReady())
    .onAppear {
      if model == nil { open(source) }
      model?.start()
    }
    .onDisappear { model?.leave() }
  }

  private var title: Text {
    switch source {
    case .daily: Text(.dailyPuzzle)
    case .level: Text(.puzzlesForYou)
    case .theme(let theme): Text(verbatim: .name(of: theme))
    }
  }

  private func open(_ next: PuzzleSource) {
    model?.leave()
    source = next
    model = puzzles.puzzle(from: next).map {
      PuzzleModel($0, store: puzzles, isRated: next.isRated, sounds: store)
    }
    model?.start()
  }

  @ViewBuilder private var nothingLeft: some View {
    let isTheme = !source.isRated
    ContentUnavailableView {
      Label(isTheme ? .themeSolved : .allPuzzlesSolved, systemImage: "checkmark.seal.fill")
        .font(.app(.title2, .bold))
    } description: {
      Text(isTheme ? .themeSolvedDetail : .allPuzzlesSolvedDetail)
        .font(.app(.body)).foregroundStyle(.inkSecondary)
    }
  }
}

/// One puzzle: what to do, the board, and what the player can ask for.
private struct PuzzleBoard: View {
  let model: PuzzleModel
  let next: () -> Void
  @Environment(AppStore.self) private var store
  @Environment(PuzzleStore.self) private var puzzles
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    GameLayout {
      GameBoard(
        BoardContent(
          position: model.position,
          lastMove: model.lastMove,
          orientation: model.orientation,
          showsCoordinates: store.showsCoordinates,
          showsLegalMoves: store.showsLegalMoves,
          arrow: arrow,
          highlight: highlight,
          onMove: model.canMove ? { model.move($0, $1) != nil } : nil))
    } above: {
      status
    } below: {
      numbers
    } beside: {
      status
      numbers
      actions
    } bottom: {
      actions.padding(.bottom, 12)
    }
    .sensoryFeedback(trigger: model.lastEvent) { _, event in event?.feedback }
    .onChange(of: announcement) { AccessibilityNotification.Announcement(announcement).post() }
  }

  private var arrow: BoardContent.Arrow? {
    if case .move(let move) = model.hint { .init(move: move, color: .hint) } else { nil }
  }

  private var highlight: BoardContent.Highlight? {
    if let square = model.wrongSquare { return .init(square: square, color: .danger) }
    if case .piece(let square) = model.hint { return .init(square: square, color: .hint) }
    return nil
  }

  // MARK: What is going on

  private enum Sign { case king, right, wrong, solution }

  private var message: (sign: Sign, title: String, detail: String) {
    func say(
      _ sign: Sign, _ title: LocalizedStringResource, _ detail: LocalizedStringResource? = nil
    ) -> (Sign, String, String) {
      (sign, String(localized: title), detail.map { String(localized: $0) } ?? "")
    }
    switch model.phase {
    case .wrong: return say(.wrong, .wrongMove, .wrongMoveDetail)
    case .solved:
      return say(
        .right, model.position.isCheckmate ? .puzzleSolvedMate : .puzzleSolved,
        model.isSolvedAtOnce ? .firstTry : nil)
    case .showingSolution, .solutionShown: return say(.solution, .thisIsSolution)
    case .waiting, .playing:
      let detail: LocalizedStringResource =
        switch model.hint {
        case .piece: .hintPiece
        case .move(let move): .hintMove(move: model.position.san(move).isolated)
        case nil: .findBestMove
        }
      if model.goesOnWell { return say(.right, .rightMove, detail) }
      return say(
        .king, model.puzzle.playerSide == .white ? .yourTurnWhite : .yourTurnBlack, detail)
    }
  }

  /// Read out after each change: the last move and what comes next.
  private var announcement: String {
    let message = message
    var detail = message.detail
    // The colour on the board says nothing to those who listen.
    if case .piece(let square) = model.hint, let piece = model.position.piece(at: square) {
      detail = String(localized: .hintPieceSpoken(piece: .name(of: piece), square: square.name))
    }
    return [model.hint == nil ? model.lastSan ?? "" : "", message.title, detail].asList
  }

  private var status: some View {
    let message = message
    // It takes the same room whatever it says, so that the board stays in its place.
    let lines = textSize.isAccessibilitySize ? 2 : 1
    return HStack(spacing: 14) {
      ZStack {
        PieceTile(piece: Piece(model.puzzle.playerSide, .king))
          .opacity(message.sign == .king ? 1 : 0)
        switch message.sign {
        case .king: EmptyView()
        case .right: StatusSign(symbol: "checkmark", color: .accent)
        case .wrong: StatusSign(symbol: "xmark", color: .danger, ink: .white)
        case .solution: StatusSign(symbol: "eye.fill", color: .accent)
        }
      }
      ZStack(alignment: .leading) {
        texts(" ", " ", lines: lines, reservesSpace: true).hidden()
        texts(message.title, message.detail, lines: lines)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 18)
    .padding(.bottom, 8)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: [message.title, message.detail].asList))
    .accessibilityAddTraits(.isHeader)
  }

  private func texts(
    _ title: String, _ detail: String, lines: Int, reservesSpace: Bool = false
  ) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(verbatim: title)
        .font(.app(.title3, .bold))
        .lineLimit(lines, reservesSpace: reservesSpace)
      if !detail.isEmpty {
        Text(verbatim: detail)
          .font(.app(.subheadline))
          .foregroundStyle(.inkSecondary)
          .lineLimit(lines, reservesSpace: reservesSpace)
      }
    }
    .minimumScaleFactor(0.7)
  }

  // MARK: The player's level

  private var numbers: some View {
    ZStack(alignment: .top) {
      result.opacity(model.isOver ? 1 : 0).accessibilityHidden(!model.isOver)
      if !model.isOver { difficulty }
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 8)
  }

  private var difficulty: some View {
    let puzzle = Text(.puzzleDifficulty(rating: "\(model.puzzle.rating)"))
    let player = Text(.yourRatingIs(rating: "\(puzzles.rating)"))
    return ViewThatFits(in: .horizontal) {
      HStack {
        puzzle.fixedSize()
        Spacer(minLength: 12)
        player.fixedSize()
      }
      VStack(alignment: .leading, spacing: 4) {
        puzzle
        player
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .font(.app(.subheadline, .medium))
    .foregroundStyle(.inkSecondary)
  }

  private var result: some View {
    let change = model.ratingChange ?? 0
    let label: LocalizedStringResource =
      change > 0
      ? .yourRatingUp(points: "\(change)")
      : change < 0 ? .yourRatingDown(points: "\(-change)") : .yourRating
    return CountsRow(counts: [
      .init(count: puzzles.rating, label: label),
      .init(count: puzzles.streak, label: .daysInRow),
    ])
    .padding(12)
    .background(Color.card, in: .rect(cornerRadius: 24))
  }

  // MARK: What the player can do

  private var actions: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 12) { buttons }
      VStack(spacing: 8) { buttons }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .padding(.horizontal, 24)
    .padding(.vertical, 8)
  }

  @ViewBuilder private var buttons: some View {
    if model.isOver {
      Button(action: next) { Text(.nextPuzzle) }.mainButton()
    } else {
      Button(action: model.showHint) {
        Label(.hint, systemImage: "lightbulb.fill").lineLimit(1).fixedSize()
      }
      .outlinedButton()
      .disabled(hintIsUsedUp)
      if model.phase == .wrong {
        Button(action: model.retry) { Text(.tryAgain).lineLimit(1).fixedSize() }.mainButton()
      } else {
        Button(action: model.showSolution) {
          Label(.showSolution, systemImage: "eye.fill").lineLimit(1).fixedSize()
        }
        .outlinedButton()
      }
    }
  }

  private var hintIsUsedUp: Bool {
    if case .move = model.hint { true } else { false }
  }
}

/// A symbol in a filled circle, as big as the picture of a piece next to a text.
private struct StatusSign: View {
  let symbol: String
  let color: Color
  var ink = Color.onAccent
  @ScaledMetric(relativeTo: .body) private var size = 46

  var body: some View {
    let size = min(size, 72)
    Image(systemName: symbol)
      .font(.system(size: size * 0.42, weight: .bold))
      .foregroundStyle(ink)
      .frame(width: size, height: size)
      .background(color, in: .circle)
  }
}
