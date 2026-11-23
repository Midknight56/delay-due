import Foundation
import HybridKit
import Testing
@testable import DelayDue

@MainActor
struct OwnerSwitchTests {
  @Test func useAccountWorkspaceArchivesThisWorkspaceBeforeSwitching() async throws {
    let device = WorkspaceFixture()
    let account = WorkspaceFixture()
    defer { device.cleanUp(); account.cleanUp() }
    let app = device.makeApp()
    let otherApp = account.makeApp()
    try #require(app.startTestWorkspace(name: "This device's studio"))
    try #require(otherApp.startTestWorkspace(name: "Account studio"))
    let workspaceKey = "workspace/\(AppModel.workspaceId)"

    let linker = WorkspaceLinker()
    linker.answer = .inUse(LinkHandle("test-credential"))
    linker.accountWorkspace = try #require(otherApp.store.records[workspaceKey])
    app.linker = linker
    try #require(app.olderWorkspaces().isEmpty)

    var archivesAtSwitch: [String] = []
    var activeNameAtSwitch: String?
    linker.onSwitch = { [weak app] in
      archivesAtSwitch = app?.olderWorkspaces().map(\.key) ?? []
      activeNameAtSwitch = app?.workspace?.name
    }

    let result = await app.linkGoogle()
    try #require(result.lineKey == nil && app.linkHandle != nil)
    #expect(app.olderWorkspaces().isEmpty)
    #expect(linker.switchAttempts == 0)
    try #require(await app.useAccountWorkspace())
    #expect(linker.switchAttempts == 1)
    #expect(activeNameAtSwitch == "This device's studio")
    #expect(app.workspace?.name == "Account studio")
    #expect(app.accountKind == "google")
    #expect(app.linkHandle == nil)
    #expect(LinkGoogleTests.ends(app).last == ["provider": .word("google"), "ok": .word("1"), "choice": .word("account")])

    let saved = try #require(app.olderWorkspaces().first)
    #expect(app.olderWorkspaces().count == 1)
    #expect(archivesAtSwitch == [saved.key])

    try #require(app.openOlderWorkspace(saved.key))
    #expect(app.workspace?.name == "This device's studio")
  }

  @Test func aDifferentOwnerDoesNotReceiveTheFirstOwnersWorkspace() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let account = RecordingAccount()
    let app = fixture.makeApp(account: account)
    app.setSync(true)
    await app.syncAccount()
    try #require(app.startTestWorkspace(name: "First owner's studio"))
    #expect(app.syncWaiting > 0)

    account.inner.set(signIn: .signedIn(uid: "uid-b"))
    await app.syncAccount()
    #expect(app.workspace == nil)
    #expect(app.syncWaiting == 0)
    #expect(!account.inner.stored.keys.contains { $0.hasPrefix("users/uid-b/") })
    #expect(!account.ops.contains { $0.path.hasPrefix("users/uid-b/") })

    account.inner.set(signIn: .signedIn(uid: "uid-test"))
    await app.syncAccount()
    #expect(app.workspace?.name == "First owner's studio")
    let path = "users/uid-test/workspaces/\(AppModel.workspaceId)"
    #expect(account.inner.stored[path]?["name"] == .string("First owner's studio"))
  }

  @Test func aNewSignInAfterAccountDeletionDoesNotSendTheOldWorkspace() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let account = RecordingAccount()
    let app = fixture.makeApp(account: account)
    app.setSync(true)
    await app.syncAccount()
    try #require(app.startTestWorkspace(name: "Old studio"))
    #expect(app.syncWaiting > 0)

    account.inner.set(signIn: .signedIn(uid: "uid-new"))
    await app.syncAccount()

    #expect(app.workspace == nil)
    #expect(!account.inner.stored.keys.contains { $0.hasPrefix("users/uid-new/") })
    #expect(!account.ops.contains { $0.path.hasPrefix("users/uid-new/") })
  }

  @Test func theFirstOwnerAdoptsAWorkspaceMadeBeforeSignIn() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let account = RecordingAccount()
    let app = fixture.makeApp(account: account)
    try #require(app.startTestWorkspace(name: "Before sign in"))

    app.setSync(true)
    await app.syncAccount()

    #expect(app.workspace?.name == "Before sign in")
    let path = "users/uid-test/workspaces/\(AppModel.workspaceId)"
    #expect(account.inner.stored[path]?["name"] == .string("Before sign in"))
  }

  /// DOMAIN-SYNC: each owner keeps its own app rows and its own waiting edits of them.
  @Test func appRowsAndTheirWaitingEditsStayWithTheirOwner() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let account = RecordingAccount()
    let app = fixture.makeApp(account: account, shared: try fixture.makeDomainShared())
    app.setSync(true)
    await app.syncAccount()
    try #require(app.startTestWorkspace(name: "First owner's studio"))
    await app.syncAccount()
    account.inner.set(online: false)
    #expect(app.commit([("things", "t1", DomainRow.thing("t1")), ("things/t1/revisions", "r1", DomainRow.thing("r1"))]))
    #expect(app.syncWaiting == 2)

    account.inner.set(online: true)
    account.inner.set(signIn: .signedIn(uid: "uid-b"))
    await app.syncAccount()
    #expect(app.store.records["things/t1"] == nil)
    #expect(app.syncWaiting == 0)
    #expect(!account.inner.stored.keys.contains { $0.hasPrefix("users/uid-b/") })

    account.inner.set(signIn: .signedIn(uid: "uid-test"))
    await app.syncAccount()
    #expect(app.store.records["things/t1/revisions/r1"] != nil)
    let ws = "users/uid-test/workspaces/\(AppModel.workspaceId)"
    #expect(account.inner.stored["\(ws)/things/t1"] != nil)
    #expect(account.inner.stored["\(ws)/things/t1/revisions/r1"] != nil)
  }
}
