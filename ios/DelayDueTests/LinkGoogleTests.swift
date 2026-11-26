import HybridKit
import Testing
@testable import DelayDue

@MainActor
final class WorkspaceLinker: GoogleLinker {
  var answer: LinkOut = .linked
  var other: OtherWorkspace? = OtherWorkspace(count: 3, savedAt: "2026-11-18T14:05:00.000Z")
  var accountWorkspace: JSONValue?
  var currentUID: String?
  var switchWorks = true
  var onSwitch: (() -> Void)?
  private(set) var isGoogle = false
  private(set) var switchAttempts = 0
  private(set) var workspacePath: String?

  func link() async -> LinkOut {
    if case .linked = answer { isGoogle = true }
    return answer
  }

  func peekWorkspace(_ handle: LinkHandle, workspacePath: String) async -> OtherWorkspace? {
    self.workspacePath = workspacePath
    return other
  }

  func useAccount(_ handle: LinkHandle) async -> Bool {
    switchAttempts += 1
    guard switchWorks else { return false }
    onSwitch?()
    isGoogle = true
    return true
  }

  func readWorkspace(workspacePath: String) async -> JSONValue? {
    self.workspacePath = workspacePath
    return accountWorkspace
  }

  var accountRows: [String: JSONValue] = [:]
  func readAppRows(workspacePath: String, table: SyncTable) async -> [String: JSONValue]? { accountRows }

  func signOut() async { isGoogle = false }
}

@MainActor
struct LinkGoogleTests {
  static let cancelledWords = "Google sign in did not finish. Try again."
  static let blockedWords = "Your browser closed the Google window. Allow popups for this site, then try again."

  private let fixture = WorkspaceFixture()
  private let linker = WorkspaceLinker()

  private func makeApp() -> AppModel {
    let app = fixture.makeApp()
    app.linker = linker
    return app
  }

  static func ends(_ app: AppModel) -> [[String: TelemetryValue]] {
    app.telemetry.ring.filter { $0.name == "link_end" }.map(\.params)
  }

  @Test func aLinkThatWorksEndsOkOnThisWorkspace() async {
    let app = makeApp()
    defer { fixture.cleanUp() }
    #expect(app.accountKind == "anonymous" || app.accountKind == "not_signed")
    #expect(await app.linkGoogle() == .linked)
    #expect(app.telemetry.ring.filter { $0.name == "link_start" }.count == 1)
    #expect(Self.ends(app) == [["provider": .word("google"), "ok": .word("1"), "choice": .word("this")]])
    #expect(app.accountKind == "google")
    #expect(LinkView.linked.lineKey == nil)
  }

  @Test func aCancelledLinkShowsTheExactRetryLine() async throws {
    let app = makeApp()
    defer { fixture.cleanUp() }
    linker.answer = .cancelled

    let result = await app.linkGoogle()
    #expect(result == .cancelled)
    let key = try #require(result.lineKey)
    #expect(key == "more.link_cancelled")
    #expect(S.t(key) == Self.cancelledWords)
    #expect(app.telemetry.ring.filter { $0.name == "link_start" }.count == 1)
    #expect(Self.ends(app) == [["provider": .word("google"), "ok": .word("0"), "reason": .word("cancelled")]])
  }

  @Test func aBlockedLinkShowsTheExactPopupLine() async throws {
    let app = makeApp()
    defer { fixture.cleanUp() }
    // The kit uses blocked for a refused window and for one closed in under four seconds.
    linker.answer = .blocked

    let result = await app.linkGoogle()
    #expect(result == .blocked)
    let key = try #require(result.lineKey)
    #expect(key == "more.link_blocked")
    #expect(S.t(key) == Self.blockedWords)
  }

  @Test func aRefusedLinkEndsFailed() async {
    let app = makeApp()
    defer { fixture.cleanUp() }
    linker.answer = .failed
    #expect(await app.linkGoogle() == .failed)
    #expect(LinkView.failed.lineKey == "more.link_failed")
    #expect(S.t("more.link_failed") != "more.link_failed")
    #expect(Self.ends(app) == [["provider": .word("google"), "ok": .word("0"), "reason": .word("failed")]])
  }

  @Test func aMissingLinkerFails() async {
    let app = fixture.makeApp()
    defer { fixture.cleanUp() }
    #expect(await app.linkGoogle() == .failed)
  }

  @Test func anAccountWithItsOwnWorkspaceShowsAClash() async {
    let app = makeApp()
    defer { fixture.cleanUp() }
    linker.answer = .inUse(LinkHandle("test-credential"))
    let result = await app.linkGoogle()
    #expect(result == .clash(theirs: 3, saved: "2026-11-18T14:05:00.000Z"))
    #expect(result.lineKey == nil)
    #expect(linker.workspacePath == "workspaces/\(AppModel.workspaceId)")
    #expect(app.linkHandle != nil)
  }

  @Test func aClashWhoseCountCannotBeReadFails() async {
    let app = makeApp()
    defer { fixture.cleanUp() }
    linker.answer = .inUse(LinkHandle("test-credential"))
    linker.other = nil
    #expect(await app.linkGoogle() == .failed)
  }

  @Test func keepingThisWorkspaceDoesNotSwitchAccounts() async throws {
    let app = makeApp()
    defer { fixture.cleanUp() }
    try #require(app.startTestWorkspace(name: "This device"))
    linker.answer = .inUse(LinkHandle("test-credential"))
    _ = await app.linkGoogle()

    app.keepThisWorkspace()

    #expect(app.workspace?.name == "This device")
    #expect(app.olderWorkspaces().isEmpty)
    #expect(app.linkHandle == nil)
    #expect(linker.switchAttempts == 0)
    #expect(Self.ends(app) == [["provider": .word("google"), "ok": .word("0"), "choice": .word("this")]])
  }

  @Test func anInvalidAccountWorkspaceLeavesThisWorkspaceInPlace() async throws {
    let app = makeApp()
    defer { fixture.cleanUp() }
    try #require(app.startTestWorkspace(name: "This device"))
    linker.answer = .inUse(LinkHandle("test-credential"))
    linker.accountWorkspace = .object(["id": .string("invalid")])
    _ = await app.linkGoogle()

    #expect(await app.useAccountWorkspace() == false)
    #expect(app.workspace?.name == "This device")
  }

  @Test func aFailedAccountSwitchLeavesThisWorkspaceInPlace() async throws {
    let app = makeApp()
    defer { fixture.cleanUp() }
    try #require(app.startTestWorkspace(name: "This device"))
    linker.answer = .inUse(LinkHandle("test-credential"))
    linker.switchWorks = false
    _ = await app.linkGoogle()

    #expect(await app.useAccountWorkspace() == false)
    #expect(app.workspace?.name == "This device")
  }
}
