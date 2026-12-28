# كش ملك (Kish Malik)

A chess app for iPhone, in Arabic and English. Play against the
computer or with someone on the same device. It works offline and collects
nothing.

- Six levels of the computer, from a beginner to the full strength of Stockfish
- Games with or without a clock, saved after every move
- Hints, a review afterwards, and a warning before a blunder if you turn it on
- Tap or drag to move, on a flat board in white and brown or white and black
- Or on a 3D board of walnut or with Damascene inlay, with a camera to turn
- Puzzles: one for each day, more at the player's level, and practice by theme
- A page for the player, with past games, and statistics for each level
- Sounds that respect the silent switch and other music
- Black and gold, on a background of chess squares
- VoiceOver, large text, Reduce Motion, Increase Contrast

## Build

You need Xcode 27 and nothing else. Open `Chess.xcodeproj` and run the scheme
`Chess`, or build in the terminal:

```sh
Tools/build.sh          # build for the simulator
Tools/build.sh test     # the tests of the app
(cd Packages/ChessCore && swift test)
(cd Packages/Stockfish && swift test)
```

Set your own bundle id and team before you run the app on a device.

## Structure

The app has three tabs. Home goes on with a game or starts one. Puzzles is
missing if there are none. More has the
player's page, the statistics, the look of the board (Theme), the settings and a
page to write to the maker of the app, at the address in `Support.email`.

- `Packages/ChessCore`: the rules, games, clocks and matches. No interface.
- `Packages/Stockfish`: the engine in C++, an actor that talks to it, the
  opponents and the review. `FakeEngine` stands in for it in tests.
- `Chess/Model`: what is saved, the game on the screen, the review, the statistics
  and the mails to the maker of the app.
- `Chess/Model/Puzzles`: puzzles, the player's progress in them and the puzzle on
  the screen. It reads `Chess/Resources/puzzles.csv` while the app can already be
  used, with the columns `id,fen,moves,rating,themes`, as on
  Lichess: the position is the one before the opponent's last move, and that move
  is the first one. `Tools/puzzles-sample.csv` has a few made up for tests. A debug
  build takes them with the argument `-puzzleFile /path/to/puzzles-sample.csv`.
  They are not in the app. See [Puzzles](#puzzles) for those that are.
- `Chess/Board`: the flat board, and what both boards share: `BoardPlay` holds
  the rules for touches. Boards are always drawn from left to right.
- `Chess/Board3D`: the 3D board. `BoardScene` holds the pieces and marks in
  RealityKit, `BoardSceneView` draws them when something changes and follows the
  fingers, and `BoardDevelop` turns light into colours. It takes iOS 18.
- `Chess/Sound`: which sound a move makes, and the engine that plays it when the
  piece lands.
- `Chess/Components` and `Chess/Screens`: the rest of the interface. `Look.swift`
  has the background, the gold frame that hides what scrolls past it, the cards and the main button. The app is
  always dark, so each colour has one value, and one for Increase Contrast.
- `Chess/Resources`: texts in `Localizable.xcstrings`, pictures, sounds and the
  fonts.
- `Tools`: scripts to build and to take screenshots. `Tools/pieces` made the
  pictures of the pieces in Blender, `Tools/boards3d` the models of the 3D
  boards, `Tools/icon` the icon and `Tools/sounds` the sounds.

## Puzzles

`Chess/Resources/puzzles.csv` has 15,287 puzzles out of the
[Lichess puzzle database](https://database.lichess.org/#puzzles), which is in the
public domain (CC0). `Tools/puzzles/select_puzzles.py` picked them: well liked,
often played, with a rating from 400 to 2499, and spread over the eight topics of
the app. To pick again, download `lichess_db_puzzle.csv.zst` from there, and then:

```sh
python3 -m pip install chess zstandard
python3 Tools/puzzles/select_puzzles.py lichess_db_puzzle.csv.zst Chess/Resources/puzzles.csv
```

The same database gives the same puzzles. A newer one changes some, and then the
number in `ChessTests/BundledPuzzlesTests.swift` has to follow. The tests there
play every puzzle to its end.

## License

GPL-3.0-or-later, see `LICENSE`. The app contains the work of others:

- [Stockfish](https://stockfishchess.org), GPL-3.0, see
  `Packages/Stockfish/README.md`
- Staunton-Pieces by clarkerubber, MIT: its knight is on the flat board, and its
  models are on the 3D boards. The other flat pieces are our own
- The colours of the 3D boards use the approximation of AgX by Benjamin Wrensch,
  MIT
- Puzzles: Lichess puzzle database, CC0
- Alexandria by The Alexandria Project Authors, SIL OFL 1.1
- [Thmanyah](https://font.thmanyah.com) by Thmanyah Publishing and Distribution, under
  its own [licence](https://font.thmanyah.com/licenses), which forbids uploading the
  files. Put `Thmanyah-Serif-Display-Bold.woff2` and `Thmanyah-Sans-Medium.woff2` in
  `Fonts` and run `python3 Tools/fonts/pack_fonts.py`, which encodes them for the app.
  Without them the app uses Alexandria
- The test for a draw by insufficient material follows
  [dartchess](https://github.com/lichess-org/dartchess), GPL-3.0

Their licences are in `Chess/Resources/Licenses`, and in the app's settings.
