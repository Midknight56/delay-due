import Foundation
import Testing
@testable import DelayDue

@MainActor
struct ClashWordsTests {
  private let mineSaved = "2026-11-20T09:00:00.000Z"
  private let theirsSaved = "2026-11-18T14:05:00.000Z"

  @Test func eachSideShowsItsCountAndDateOrOnlyItsCount() {
    #expect(ClashCard.side(2, mineSaved) == "2 records, saved \(Dates.medium("2026-11-20"))")
    #expect(ClashCard.side(5, theirsSaved) == "5 records, saved \(Dates.medium("2026-11-18"))")
    #expect(ClashCard.side(5, nil) == "5 records")
  }

  @Test func aFirestoreTimeReadsAsIsoText() {
    #expect(FirebaseGoogleLinker.savedAt(theirsSaved) == theirsSaved)
    #expect(FirebaseGoogleLinker.savedAt("") == nil && FirebaseGoogleLinker.savedAt(nil) == nil && FirebaseGoogleLinker.savedAt(7) == nil)
    #expect(FirebaseGoogleLinker.savedAt(Date(timeIntervalSince1970: 1_795_000_000)) == "2026-11-18T11:06:40.000Z")
  }
}
