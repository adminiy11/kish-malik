import ChessCore
import SwiftUI

/// The tab of the puzzles: today's, and ways to more of them.
struct PuzzlesView: View {
  private enum Page: Hashable {
    case solve(PuzzleSource)
    case themes
  }

  @Environment(AppStore.self) private var store
  @Environment(PuzzleStore.self) private var puzzles
  @Environment(\.scenePhase) private var scenePhase
  @State private var path: [Page] = []

  var body: some View {
    NavigationStack(path: $path) {
      GeometryReader { proxy in
        if puzzles.library == nil {
          // For the moment until the puzzles are read.
          ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).appBackground()
        } else if proxy.size.width > proxy.size.height {
          HStack(spacing: 0) {
            board.padding(24)
            list(boardSize: nil)
          }
          .appBackground()
        } else {
          list(boardSize: min(proxy.size.width * 0.56, proxy.size.height * 0.42))
        }
      }
      .navigationTitle(Text(.puzzles))
      .navigationDestination(for: Page.self) { page in
        switch page {
        case .solve(let source): PuzzleView(source)
        case .themes: PuzzleThemesView { path.append(.solve(.theme($0))) }
        }
      }
    }
    .onAppear { puzzles.checkDay() }
    .onChange(of: scenePhase) { puzzles.checkDay() }
    .onReceive(
      NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)
    ) { _ in puzzles.checkDay() }
  }

  private func list(boardSize: CGFloat?) -> some View {
    List {
      Section { daily(boardSize) }.cardRows()
      Section {
        NavigationLink(value: Page.solve(.level)) {
          IconRow(
            title: .puzzlesForYou, symbol: "target", detail: .puzzlesForYouDetail,
            value: Text(verbatim: "\(puzzles.rating)")
              .font(.app(.subheadline)).foregroundStyle(.inkSecondary)
          )
          .accessibilityElement(children: .combine)
        }
        NavigationLink(value: Page.themes) {
          IconRow(
            title: .puzzlesByTheme, symbol: "square.grid.2x2.fill", detail: .puzzlesByThemeDetail
          )
          .accessibilityElement(children: .combine)
        }
        IconRow(
          title: .daysInRow, symbol: "flame.fill",
          value: Text(verbatim: "\(puzzles.streak)").font(.app(.body, .semibold))
        )
        .accessibilityElement(children: .combine)
      }
      .cardRows()
    }
    .listSectionSpacing(16)
    // Next to the board, the background is that of both.
    .cardList(hasBackground: boardSize != nil)
  }

  // MARK: Today's puzzle

  private var isSolved: Bool { puzzles.dailyPuzzle.map(puzzles.isSolved) ?? false }

  private func daily(_ boardSize: CGFloat?) -> some View {
    VStack(spacing: 16) {
      ViewThatFits(in: .horizontal) {
        HStack {
          dailyTitle.fixedSize()
          Spacer(minLength: 12)
          dailyDetail.fixedSize()
        }
        VStack(alignment: .leading, spacing: 4) {
          dailyTitle
          dailyDetail
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .accessibilityElement(children: .combine)
      if let boardSize { board.frame(width: boardSize, height: boardSize) }
      Button {
        path.append(.solve(isSolved ? .level : .daily))
      } label: {
        Text(isSolved ? .puzzlesForYou : .solvePuzzle)
      }
      .mainButton()
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 6)
  }

  private var dailyTitle: some View { Text(.dailyPuzzle).font(.app(.body, .bold)) }

  @ViewBuilder private var dailyDetail: some View {
    if isSolved {
      // A label would stretch in a list.
      HStack(spacing: 6) {
        Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
        Text(.solvedToday)
      }
      .font(.app(.subheadline, .semibold))
      .foregroundStyle(.accent)
    } else {
      Text(task).font(.app(.subheadline)).foregroundStyle(.inkSecondary)
    }
  }

  private var task: LocalizedStringResource {
    puzzles.dailyPuzzle?.playerSide == .black ? .blackPlaysAndWins : .whitePlaysAndWins
  }

  private var board: some View {
    let puzzle = puzzles.dailyPuzzle
    return BoardView(
      BoardContent(
        position: puzzle?.position ?? .initial, lastMove: puzzle?.moves[0],
        orientation: puzzle?.playerSide ?? .white, showsCoordinates: store.showsCoordinates),
      style: store.boardStyle
    )
    .contentShape(.rect)
    .onTapGesture { path.append(.solve(.daily)) }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      Text(verbatim: [String(localized: .dailyPuzzle), String(localized: task)].asList)
    )
    .accessibilityAddTraits(.isImage)
  }
}

/// What puzzles can be about, and how many are solved.
struct PuzzleThemesView: View {
  static let themes: [(theme: PuzzleTheme, symbol: String)] = [
    ("mateIn1", "1.circle.fill"), ("mateIn2", "2.circle.fill"), ("fork", "arrow.triangle.branch"),
    ("pin", "pin.fill"), ("skewer", "arrow.up.right"), ("sacrifice", "gift.fill"),
    ("discoveredAttack", "burst.fill"), ("endgame", "flag.pattern.checkered"),
  ].map { (PuzzleTheme(rawValue: $0.0), $0.1) }

  let open: (PuzzleTheme) -> Void
  @Environment(PuzzleStore.self) private var puzzles

  var body: some View {
    List {
      Section {
        ForEach(Self.themes, id: \.theme) { theme, symbol in
          let count = puzzles.count(about: theme)
          if count.total > 0 { row(theme, symbol, count) }
        }
      }
      .cardRows()
    }
    .cardList()
    .navigationTitle(Text(.puzzlesByTheme))
    .navigationBarTitleDisplayMode(.inline)
  }

  private func row(
    _ theme: PuzzleTheme, _ symbol: String, _ count: (solved: Int, total: Int)
  ) -> some View {
    Button {
      open(theme)
    } label: {
      HStack(spacing: 5) {
        IconRow(
          verbatim: .name(of: theme), symbol: symbol, detail: .detail(of: theme),
          value: Text(verbatim: "\(count.solved)/\(count.total)".isolated)
            .font(.app(.subheadline)).foregroundStyle(.inkSecondary)
            .accessibilityLabel(
              Text(.solvedOf(solved: "\(count.solved)", total: "\(count.total)"))))
        Spacer(minLength: 0)
        RowChevron()
      }
      .contentShape(.rect)
      .accessibilityElement(children: .combine)
    }
    .buttonStyle(.plain)
  }
}
