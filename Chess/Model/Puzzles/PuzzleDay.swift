import Foundation

/// A day where the player is, as the number of days since 1 January 1970. It is
/// the same number for everyone who has this date, whatever calendar they use.
nonisolated struct PuzzleDay: Hashable, Sendable {
  let number: Int

  init(number: Int) { self.number = number }

  init(_ date: Date = .now, in zone: TimeZone = .autoupdatingCurrent) {
    let local = date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))
    number = Int((local / 86_400).rounded(.down))
  }
}
