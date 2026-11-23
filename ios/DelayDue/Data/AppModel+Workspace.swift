import Foundation
import HybridKit

extension AppModel {
  func finishTour(skipped: Bool = false) {
    guard !prefs.tourDone else { return }
    var finished = prefs
    finished.tourDone = true
    if commitPrivate([("prefs", "self", finished)]) {
      log("tour_end", ["skipped": .word(skipped ? "1" : "0")])
    }
  }

  @discardableResult
  /// fields: the app's own workspace fields, collected by the app's setup screen ([:] in the shell).
  func startWorkspace(name: String, fields: [String: JSONValue] = [:]) -> Bool {
    guard !accountSwitching, !deletingData, !storeUnreadable else { return false }
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let stamp = Dates.stamp()
    let workspace = Workspace(id: Self.workspaceId, name: name, createdAt: stamp, updatedAt: stamp, fields: fields)
    do {
      guard try store.insert(workspace, kind: "workspace", id: workspace.id) else { return false }
      reload()
      journalSync(put: [("workspace", workspace.id)], remove: [])
      return true
    } catch {
      lastError = String(describing: error)
      log("error_shown", ["code": .word("save_failed")])
      return false
    }
  }

  var archiveFolder: URL { folder.appending(path: "archive") }

  func deleteScopeWords() -> String {
    var lines = [S.t("delete.scope_local")]
    if consent.syncOn && !deleteNeedsSignal { lines.append(S.t("delete.scope_cloud")) }
    let older = olderWorkspaces().count
    if older > 0 { lines.append(S.t("delete.scope_archives", ["n": older])) }
    return lines.joined(separator: "\n")
  }

  func deleteAllData() async {
    guard !deletingData, !accountSwitching else { return }
    deletingData = true
    log("delete_data_start")
    syncFlag.set(false)
    refreshCloudFlag()
    await syncChain?.value
    await queueChain?.value
    await linker?.signOut()
    signedIn = false
    linkHandle = nil
    try? await syncJournal?.clear()
    try? await deleteDeviceData(stores: [UserDefaultsStore(defaults)], ledger: ai.ledger.store, cache: localCache)
    await jobStore.clearLocal()
    try? store.clear()
    try? privateStore.clear()
    for url in [archiveFolder, exportFolder, folder.appending(path: "owners")] {
      try? FileManager.default.removeItem(at: url)
    }
    defaults.removeObject(forKey: Self.ownerKey)
    syncWaiting = 0
    syncProblems = [:]
    syncConflicts = []
    prefs = Prefs(deviceId: Dates.newId())
    consent = Consent(ownerKey: "device", updatedAt: Dates.stamp())
    deletingData = false
    reload()
    await refreshJobs()
    log("delete_data_end")
  }
}
