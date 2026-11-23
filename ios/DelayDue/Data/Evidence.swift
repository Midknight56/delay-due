import DelayLogic
import Foundation
import HybridKit
import UIKit

nonisolated struct EvidenceEntry: Codable, Identifiable {
  static let photoLimit = 15 * 1024 * 1024

  let id: String
  let caseId: String
  let at: String
  let kind: String
  let text: String
  let photoLocalId: String?

  enum CodingKeys: String, CodingKey {
    case id, at, kind, text
    case caseId = "case_id", photoLocalId = "photo_local_id"
  }

  var day: String { String(at.prefix(10)) }
}

extension AppModel {
  func evidence(_ caseId: String) -> [EvidenceEntry] {
    guard caseRow(caseId) != nil else { return [] }
    return evidenceEvents.filter { $0.caseId == caseId }
      .sorted { ($0.at, $0.id) > ($1.at, $1.id) }
  }

  func evidenceSummary(_ caseId: String) -> String {
    let n = evidence(caseId).count
    return S.t(n == 0 ? "evidence.empty" : n == 1 ? "evidence.one" : "evidence.many", ["n": n])
  }

  /// Save the bytes before publishing the event. The private store moves with the owner and is cleared with their data.
  func addEvidence(_ caseId: String, day: String, note: String, photo: Data? = nil) -> Bool {
    let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !deletingData, !accountSwitching, workspace != nil, caseRow(caseId) != nil,
          CalendarDay.parse(day) != nil, text.unicodeScalars.count <= 2000, !text.isEmpty || photo != nil else { return false }
    let id = RecordIds.newId()
    let photoId = photo.map { _ in "evidence/\(id)" }
    if let photo {
      guard photo.count <= EvidenceEntry.photoLimit, UIImage(data: photo) != nil,
            commitPrivate([("evidence_photo", id, photo)]) else { return false }
    }
    let entry = EvidenceEntry(id: id, caseId: caseId, at: day + "T00:00:00.000Z",
                              kind: photo == nil ? "note" : "photo", text: text, photoLocalId: photoId)
    if commit([("cases/\(caseId)/events", id, entry)]) { return true }
    if photo != nil { try? privateStore.remove("evidence_photo", id) }
    return false
  }

  func evidencePhoto(_ entry: EvidenceEntry) -> Data? {
    guard entry.kind == "photo", entry.photoLocalId == "evidence/\(entry.id)" else { return nil }
    return privateStore.get("evidence_photo", entry.id, as: Data.self)
  }
}
