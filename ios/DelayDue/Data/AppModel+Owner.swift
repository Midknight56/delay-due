import Foundation
import HybridKit

/// A different account gets its own local workspace, journal, queue and archives.
extension AppModel {
  static let ownerKey = "delay-due.ownerUid"
  /// What one owner holds in the device folder.
  static let ownerFiles = ["workspace.json", "workspace.json.damaged", "private.json", "private.json.damaged",
                           "sync-journal.json", "jobs.json", "jobs.json.damaged", "archive", "exports"]

  func ownerFolder(_ uid: String) -> URL {
    let safe = uid.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    let key = safe == uid && !safe.isEmpty ? safe : Self.sha(uid)
    return folder.appending(path: "owners/\(key)")
  }

  /// Moves files together and rolls back any completed moves on failure.
  func moveOwnerFiles(_ groups: [(names: [String], from: URL, to: URL)]) throws {
    let files = FileManager.default
    var moved: [(from: URL, to: URL)] = []
    do {
      for group in groups {
        for name in group.names {
          let source = group.from.appending(path: name)
          guard files.fileExists(atPath: source.path) else { continue }
          try files.createDirectory(at: group.to, withIntermediateDirectories: true)
          let target = group.to.appending(path: name)
          try files.moveItem(at: source, to: target)
          moved.append((source, target))
        }
      }
    } catch {
      for move in moved.reversed() { try? files.moveItem(at: move.to, to: move.from) }
      throw error
    }
  }

  @discardableResult
  func adoptOwner(_ uid: String) async -> Bool {
    guard let owner = defaults.string(forKey: Self.ownerKey) else {
      defaults.set(uid, forKey: Self.ownerKey)
      return true
    }
    guard owner != uid else { return true }
    await queueChain?.value
    let out = ownerFolder(owner)
    let back = ownerFolder(uid)
    do {
      try moveOwnerFiles([(Self.ownerFiles, folder, out), (Self.ownerFiles, back, folder)])
    } catch {
      lastError = String(describing: error)
      return false
    }
    defaults.set(uid, forKey: Self.ownerKey)
    let keepPrefs = prefs
    var keepConsent = consent
    store.load()
    privateStore.load()
    keepConsent.fileGrants = privateStore.get("consent", "self", as: Consent.self)?.fileGrants ?? []
    await jobStore.load()
    commitPrivate([("prefs", "self", keepPrefs), ("consent", "self", keepConsent)])
    syncProblems = [:]
    syncConflicts = []
    reload()
    await applyFinishedJobs()
    await refreshJobs()
    await refreshWaiting()
    return true
  }
}
