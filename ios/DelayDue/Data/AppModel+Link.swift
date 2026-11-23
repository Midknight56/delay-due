import Foundation
import HybridKit

struct LinkHandle: @unchecked Sendable {
  let value: Any
  init(_ value: Any) { self.value = value }
}

enum LinkOut {
  case linked
  case inUse(LinkHandle)
  case cancelled
  case blocked
  case failed
}

enum LinkView: Equatable {
  case linked
  case clash(theirs: Int, saved: String?)
  case cancelled
  case blocked
  case failed

  var lineKey: String? {
    switch self {
    case .cancelled: "more.link_cancelled"
    case .blocked: "more.link_blocked"
    case .failed: "more.link_failed"
    default: nil
    }
  }
}

struct OtherWorkspace: Equatable {
  let count: Int
  let savedAt: String?
}

protocol GoogleLinker: AnyObject {
  var isGoogle: Bool { get }
  var currentUID: String? { get }
  func link() async -> LinkOut
  func peekWorkspace(_ handle: LinkHandle, workspacePath: String) async -> OtherWorkspace?
  func useAccount(_ handle: LinkHandle) async -> Bool
  func readWorkspace(workspacePath: String) async -> JSONValue?
  /// The chosen account's app rows under the workspace (the table's collections, nested ones one level down), by their
  /// path under `users/{uid}/`. Nil when the read fails.
  func readAppRows(workspacePath: String, table: SyncTable) async -> [String: JSONValue]?
  func signOut() async
}

extension GoogleLinker {
  var currentUID: String? { nil }
  /// Test linkers with no app rows; the Firebase linker reads the account.
  func readAppRows(workspacePath: String, table: SyncTable) async -> [String: JSONValue]? { [:] }
}

extension AppModel {
  static var workspacePath: String { "workspaces/\(workspaceId)" }

  var accountKind: String {
    if linker?.isGoogle == true { return "google" }
    return signedIn || linker?.currentUID != nil ? "anonymous" : "not_signed"
  }

  func linkGoogle() async -> LinkView {
    log("link_start", ["provider": .word("google")])
    guard !accountSwitching, !deletingData, let linker else { return linkFailed(.failed) }
    linkHandle = nil
    switch await linker.link() {
    case .linked:
      signedIn = true
      log("link_end", ["provider": .word("google"), "ok": .word("1"), "choice": .word("this")])
      return .linked
    case let .inUse(handle):
      guard let theirs = await linker.peekWorkspace(handle, workspacePath: Self.workspacePath) else { return linkFailed(.failed) }
      linkHandle = handle
      return .clash(theirs: theirs.count, saved: theirs.savedAt)
    case .cancelled: return linkFailed(.cancelled)
    case .blocked: return linkFailed(.blocked)
    case .failed: return linkFailed(.failed)
    }
  }

  private func linkFailed(_ view: LinkView) -> LinkView {
    let reason = view == .cancelled ? "cancelled" : view == .blocked ? "blocked" : "failed"
    let params: [String: TelemetryValue] = ["provider": .word("google"), "ok": .word("0"), "reason": .word(reason)]
    log("link_end", events.allows("link_end", params) ? params : params.merging(["reason": .word("failed")]) { _, fallback in fallback })
    return view
  }

  func keepThisWorkspace() {
    linkHandle = nil
    log("link_end", ["provider": .word("google"), "ok": .word("0"), "choice": .word("this")])
  }

  func useAccountWorkspace() async -> Bool {
    guard !accountSwitching, !deletingData, let linker, let handle = linkHandle else { return false }
    // Pause sync until the account and the local workspace agree again.
    accountSwitching = true
    syncFlag.set(false)
    refreshCloudFlag()
    defer {
      accountSwitching = false
      syncFlag.set(consent.syncOn)
      refreshCloudFlag()
    }
    await syncChain?.value
    await queueChain?.value

    var archived: String?
    if workspace != nil {
      guard let copy = copyJSON(), let key = keepOlder(copy) else { _ = linkFailed(.failed); return false }
      archived = key
    }
    guard await linker.useAccount(handle) else {
      if let archived { discardOlder(archived) }
      _ = linkFailed(.failed)
      return false
    }

    linkHandle = nil
    guard let record = await linker.readWorkspace(workspacePath: Self.workspacePath),
          record == .null || validWorkspace(record),
          let tree = syncTable.collections.isEmpty || record == .null
            ? [:] : await linker.readAppRows(workspacePath: Self.workspacePath, table: syncTable) else {
      await linker.signOut()
      signedIn = false
      if let archived { discardOlder(archived) }
      _ = linkFailed(.failed)
      return false
    }
    let previousOwner = defaults.string(forKey: Self.ownerKey)
    let parked = previousOwner.map(ownerFolder) ?? archiveFolder.appending(path: "pending-\(Dates.newId())")
    let parkedFiles = ["sync-journal.json", "jobs.json", "jobs.json.damaged"]
    do {
      // Move the old queue and journal out of the active account before installing the server copy.
      try moveOwnerFiles([(parkedFiles, folder, parked)])
      do {
        let root: [(kind: String, id: String, value: JSONValue)] = record == .null ? [] : [("workspace", Self.workspaceId, record)]
        try store.replace(kinds: ["workspace", "applied_job"] + syncTable.top, with: root + pulledRows(tree))
      } catch {
        try? moveOwnerFiles([(parkedFiles, parked, folder)])
        throw error
      }
    } catch {
      await linker.signOut()
      signedIn = false
      if let archived { discardOlder(archived) }
      lastError = String(describing: error)
      _ = linkFailed(.failed)
      return false
    }
    if let uid = linker.currentUID {
      defaults.set(uid, forKey: Self.ownerKey)
    } else {
      defaults.removeObject(forKey: Self.ownerKey)
    }
    await jobStore.load()
    consent.fileGrants = []
    saveConsent()
    await refreshJobs()
    syncWaiting = 0
    syncProblems = [:]
    syncConflicts = []
    signedIn = true
    reload()
    log("link_end", ["provider": .word("google"), "ok": .word("1"), "choice": .word("account")])
    return true
  }

  var signOutWarning: String? {
    pendingSync > 0 ? S.t("more.sign_out_warn", ["n": pendingSync]) : nil
  }

  func signOutAccount() async {
    log("sign_out_start")
    await syncChain?.value
    await linker?.signOut()
    signedIn = false
    log("sign_out_end", ["ok": .word("1")])
  }
}
