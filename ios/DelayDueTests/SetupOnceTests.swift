import Foundation
import Testing
@testable import DelayDue

@MainActor
struct SetupOnceTests {
  @Test func aSavedWorkspaceReloadsEvenWhenTheTourIsUnfinished() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    try #require(app.startTestWorkspace(name: "Studio"))
    #expect(app.prefs.tourDone == false)

    let reopened = fixture.makeApp()
    #expect(reopened.workspace?.name == "Studio")
    #expect(reopened.prefs.tourDone == false)
  }

  @Test func startingTwiceLeavesExactlyTheFirstWorkspaceOnDisk() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()

    try #require(app.startTestWorkspace(name: "Studio"))
    let storedURL = app.store.url
    let files = FileManager.default
    let firstWrite = try Data(contentsOf: storedURL)
    let firstAttributes = try files.attributesOfItem(atPath: storedURL.path)
    let firstFileNumber = try #require(firstAttributes[.systemFileNumber] as? NSNumber)
    #expect(app.startTestWorkspace(name: "Second workspace") == false)
    #expect(try Data(contentsOf: storedURL) == firstWrite)
    let secondAttributes = try files.attributesOfItem(atPath: storedURL.path)
    #expect(secondAttributes[.systemFileNumber] as? NSNumber == firstFileNumber)

    let reopened = fixture.makeApp()
    let workspaces = reopened.store.all("workspace", as: Workspace.self)
    #expect(reopened.store.records.keys.filter { $0.hasPrefix("workspace/") }.count == 1)
    #expect(workspaces.map(\.name) == ["Studio"])
    #expect(reopened.workspace?.name == "Studio")
  }

  @Test func finishingTheTourWithAWorkspaceMarksTheTourDone() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    #expect(app.prefs.tourDone == false)
    // The workspace arrives before the tour completion is handled.
    try #require(app.startTestWorkspace(name: "Studio"))
    app.finishTour()

    #expect(app.prefs.tourDone)
  }
}
