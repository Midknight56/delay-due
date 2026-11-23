import Foundation
import HybridKit

nonisolated struct Workspace: Codable, Equatable, Sendable {
  let id: String
  var name: String
  var schemaVersion = 1
  var revision = 1
  var createdAt: String
  var updatedAt: String
  /// The app's own fields from its workspace_fields.schema.json, kept beside the shell fields through every save.
  var fields: [String: JSONValue] = [:]

  enum CodingKeys: String, CodingKey, CaseIterable {
    case id, name, revision
    case schemaVersion = "schema_version"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }

  init(id: String, name: String, schemaVersion: Int = 1, revision: Int = 1, createdAt: String, updatedAt: String,
       fields: [String: JSONValue] = [:]) {
    self.id = id
    self.name = name
    self.schemaVersion = schemaVersion
    self.revision = revision
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.fields = fields
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    name = try c.decode(String.self, forKey: .name)
    schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
    revision = try c.decode(Int.self, forKey: .revision)
    createdAt = try c.decode(String.self, forKey: .createdAt)
    updatedAt = try c.decode(String.self, forKey: .updatedAt)
    let shell = Set(CodingKeys.allCases.map(\.rawValue))
    let all = try decoder.container(keyedBy: FieldKey.self)
    for key in all.allKeys where !shell.contains(key.stringValue) {
      fields[key.stringValue] = try all.decode(PlainJSON.self, forKey: key).value
    }
  }

  func encode(to encoder: Encoder) throws {
    var all = encoder.container(keyedBy: FieldKey.self)
    for (key, value) in fields { try all.encode(PlainJSON(value), forKey: FieldKey(key)) }
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(name, forKey: .name)
    try c.encode(schemaVersion, forKey: .schemaVersion)
    try c.encode(revision, forKey: .revision)
    try c.encode(createdAt, forKey: .createdAt)
    try c.encode(updatedAt, forKey: .updatedAt)
  }
}

/// Any key in a record, for fields the shell does not name.
nonisolated struct FieldKey: CodingKey {
  let stringValue: String
  var intValue: Int? { nil }
  init(_ key: String) { stringValue = key }
  init?(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { nil }
}

/// A JSON value read or written through Codable.
nonisolated struct PlainJSON: Codable {
  let value: JSONValue
  init(_ value: JSONValue) { self.value = value }

  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if c.decodeNil() { value = .null }
    else if let b = try? c.decode(Bool.self) { value = .bool(b) }
    else if let n = try? c.decode(Double.self) { value = .number(n) }
    else if let s = try? c.decode(String.self) { value = .string(s) }
    else if let a = try? c.decode([PlainJSON].self) { value = .array(a.map(\.value)) }
    else { value = .object(try c.decode([String: PlainJSON].self).mapValues(\.value)) }
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.singleValueContainer()
    switch value {
    case .null: try c.encodeNil()
    case let .bool(b): try c.encode(b)
    case let .number(n): try c.encode(n)
    case let .string(s): try c.encode(s)
    case let .array(a): try c.encode(a.map(PlainJSON.init))
    case let .object(o): try c.encode(o.mapValues(PlainJSON.init))
    }
  }
}

nonisolated struct AppliedJob: Codable {
  let id: String
}

struct Prefs: Codable, Equatable {
  var schemaVersion = 1
  var deviceId: String
  var tourDone = false
  /// yes, no or unknown, as web and Android write it; the shared prefs schema requires it.
  var privateDevice = "unknown"

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case deviceId = "device_id"
    case tourDone = "tour_done"
    case privateDevice = "private_device"
  }

  init(schemaVersion: Int = 1, deviceId: String, tourDone: Bool = false, privateDevice: String = "unknown") {
    self.schemaVersion = schemaVersion
    self.deviceId = deviceId
    self.tourDone = tourDone
    self.privateDevice = privateDevice
  }

  /// Prefs saved before private_device existed still load, as unknown.
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
    deviceId = try c.decode(String.self, forKey: .deviceId)
    tourDone = try c.decodeIfPresent(Bool.self, forKey: .tourDone) ?? false
    privateDevice = try c.decodeIfPresent(String.self, forKey: .privateDevice) ?? "unknown"
  }
}

struct Consent: Codable, Equatable {
  struct FileGrant: Codable, Equatable {
    var workId: String
    var payloadSha256: String
    var promptVersion: Int
    var grantedAt: String

    enum CodingKeys: String, CodingKey {
      case workId = "work_id"
      case payloadSha256 = "payload_sha256"
      case promptVersion = "prompt_version"
      case grantedAt = "granted_at"
    }
  }

  var schemaVersion = 1
  var ownerKey: String
  var syncOn = false
  var cloudHelpOn = false
  var adult = "unknown"
  var currentCountry: String?
  var textFeatures: [String] = []
  var fileGrants: [FileGrant] = []
  var updatedAt: String

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case ownerKey = "owner_key"
    case syncOn = "sync_on"
    case cloudHelpOn = "cloud_help_on"
    case adult
    case currentCountry = "current_country"
    case textFeatures = "text_features"
    case fileGrants = "file_grants"
    case updatedAt = "updated_at"
  }
}

/// The details shown in What goes up.
struct PayloadLogRec: Codable, Equatable, Identifiable {
  var schemaVersion = 1
  var attemptId: String
  var feature: String
  var at: String
  var promptVersion = 1
  var payloadSha256: String
  var contentBytes: Int
  var displayText: String

  var id: String { attemptId }

  enum CodingKeys: String, CodingKey {
    case schemaVersion = "schema_version"
    case attemptId = "attempt_id"
    case feature, at
    case promptVersion = "prompt_version"
    case payloadSha256 = "payload_sha256"
    case contentBytes = "content_bytes"
    case displayText = "display_text"
  }
}
