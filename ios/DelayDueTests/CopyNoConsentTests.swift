import Foundation
import Testing
@testable import DelayDue

/// A workspace copy excludes consent and preferences. A copy opened
/// later must not bring a cloud yes with it.
@MainActor
struct CopyNoConsentTests {
  @Test func aCopyHoldsNoConsentAndNoPrefs() throws {
    let r = Rig()
    r.app.answerEligibility(adult: true, country: "US")
    r.app.consent.cloudHelpOn = true
    r.app.saveConsent()
    r.app.savePrefs()
    let url = try #require(r.app.makeArchive())
    let text = try String(contentsOf: url, encoding: .utf8)
    for word in ["consent/", "prefs/", "cloud_help_on", "\"adult\"", "current_country"] { #expect(!text.contains(word), "the copy holds \(word)") }
    #expect(text.contains(AppModel.workspaceId), "the workspace is in the copy")
  }
}
