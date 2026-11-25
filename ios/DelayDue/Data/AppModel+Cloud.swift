import Foundation
import HybridKit

extension AppModel {
  var cloudCountries: [String] {
    let url = shared.appending(path: "rules/cloud-regions.json")
    struct Regions: Decodable { let codes: [String] }
    let data = try? Data(contentsOf: url)
    return data.flatMap { try? JSONDecoder().decode(Regions.self, from: $0) }?.codes ?? []
  }

  var cloudHelpPassesGlobal: Bool { cloudBlock(text: "") == nil }

  func cloudBlock(text: String, personalFields: [String] = []) -> String? {
    if !consent.cloudHelpOn { return S.t("err.cloud_help_off") }
    if consent.adult != "yes" { return S.t("more.cloud_reason_age") }
    guard let country = consent.currentCountry else { return S.t("up.pick_country") }
    if !remoteFresh { return S.t("more.cloud_reason_fetch") }
    if !remoteCloudEnabled || !cloudCountries.contains(country) { return S.t("more.cloud_reason_country") }
    if personalScan.hit(text, values: personalFields + personalValues() + storedPersonalValues()) { return S.t("up.personal") }
    return nil
  }

  /// The saved values the send check holds, read again at every check: device only fields at any depth in the app
  /// rows, and typed text in the private rows whatever the field name (PrivateValues), as web and Android.
  func storedPersonalValues() -> [String] {
    Array(Set(syncTable.storedPersonalValues(appRows().values) + PrivateValues.values(privateStore.records, enumWords: enumWords)))
  }

  /// The airline's words cannot be read here: no on device model and Cloud help closed (web cannotReadHere).
  var cannotReadHere: Bool { gateState != .ready && !cloudHelpPassesGlobal }

  /// Why, as the Verdict and the Case row say it: Cloud help off, or on but closed (no settings check yet, offline,
  /// not allowed). Nil when the words can be read here.
  var cannotReadWords: String? {
    cannotReadHere ? S.t(consent.cloudHelpOn ? "verdict.cloud_closed" : "verdict.no_model") : nil
  }

  var cloudReason: String? {
    consent.cloudHelpOn ? cloudBlock(text: "") : nil
  }

  static func countryName(_ code: String) -> String {
    S.table.table["country.\(code)"] ?? Locale(identifier: "en_US").localizedString(forRegionCode: code) ?? code
  }

  func setCloudHelp(_ on: Bool) {
    consent.cloudHelpOn = on
    if !on {
      consent.fileGrants = []
      consent.textFeatures = []
    }
    guard saveConsent() else { return }
    log("cloud_switch", ["on": .word(on ? "1" : "0")])
    if !on {
      Task {
        for job in await jobStore.all() where job.isLive { await cancelJob(job.id) }
      }
    }
  }

  func setSync(_ on: Bool) {
    let saved = act("sync_change", ["on": on ? "1" : "0"]) {
      consent.syncOn = on
      return saveConsent()
    }
    guard saved else { return }
    log("sync_switch", ["on": .word(on ? "1" : "0")])
    if on { Task { await syncAccount() } }
  }

  func answerEligibility(adult: Bool, country: String?) {
    consent.adult = adult ? "yes" : "no"
    consent.currentCountry = country
    saveConsent()
  }

  static let payloadLimit = 50

  struct SendRequest: Identifiable {
    let id = UUID()
    let feature: String
    let title: String
    let modelName: String
    let text: String
    /// Pictures that go up with the text. The send sheet shows each one, and Send waits for the image tick.
    var files: [FilePart] = []
  }

  func recordSend(_ request: SendRequest) -> Bool {
    let attemptId = request.feature == Self.letterFeature ? request.id.uuidString.lowercased() : Dates.newId()
    let record = PayloadLogRec(attemptId: attemptId, feature: request.feature, at: Dates.stamp(),
                               payloadSha256: Self.sha(request.text),
                               contentBytes: request.text.utf8.count + request.files.reduce(0) { $0 + $1.data.count },
                               displayText: request.text)
    guard commitPrivate([("payload_log", record.attemptId, record)]) else { return false }
    try? privateStore.remove(payloads.dropFirst(Self.payloadLimit).map { ("payload_log", $0.attemptId) })
    reload()
    return true
  }
}
