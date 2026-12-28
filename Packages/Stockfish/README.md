# Stockfish

The chess engine of the app, and the Swift code that talks to it.

- `Sources/CStockfish`: Stockfish 19 with a small network (about 1 MB) built in.
- `Sources/ChessEngine`: questions to the engine, the computer's six players, and the review of a game.
- `Sources/FakeEngine`: a stand-in for tests.

## Where the engine comes from

`Sources/CStockfish` is a copy of `ios/multistockfish_light` from the package
[multistockfish_light](https://pub.dev/packages/multistockfish_light) 0.2.1 by Lichess,
which is [Stockfish](https://stockfishchess.org) 19 with these changes by its authors:

- the engine reads and writes private streams instead of the standard ones (`sfio`);
- the smaller `p_hm` network by sscg13 and Niklas Fiekas;
- the namespace `StockfishLight`.

Changes made here, 25 December 2026:

- the dependency on Flutter is gone. `Package.swift` is new, and there is a module map for Swift;
- the engine is optimized in debug builds as well;
- `tests`, `scripts` and `src/universal` of Stockfish are left out, since nothing here uses them.

The C++ files themselves are not changed.

## License

Stockfish and multistockfish are under the GNU General Public License, version 3. See `LICENSE`,
and `AUTHORS` and `Copying.txt` in `Sources/CStockfish/StockfishLight`.
