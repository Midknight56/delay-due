import Foundation

enum Launch {
  #if DEBUG
  private static var args: [String] { ProcessInfo.processInfo.arguments }

  static func value(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
  }

  static var screen: String? { value("-screen") }
  static var fresh: Bool { args.contains("-fresh") }
  static var offline: Bool { args.contains("-offline") }
  static var seed: Bool { args.contains("-seed") }
  /// With -seed: one open draft and one answered case (Data/Cases.swift `seedCases`).
  static var seedCases: Bool { args.contains("-seedCases") }
  static var fakeModel: Bool { args.contains("-fakeModel") }
  /// Start the Cases list on Done, for the redesign pictures.
  static var filterDone: Bool { args.contains("-filterDone") }
  /// Press Write when the Letter sheet opens, for the redesign pictures.
  static var autoWrite: Bool { args.contains("-autoWrite") }
  /// Open Why on the Verdict sheet, for the redesign pictures.
  static var showWhy: Bool { args.contains("-showWhy") }
  static var modelMissing: Bool { args.contains("-modelMissing") }
  static var modelDownloading: Bool { args.contains("-modelDownloading") }
  static var textScale: Double? { value("-textScale").flatMap(Double.init) }
  #else
  static func value(_ flag: String) -> String? { nil }
  static var screen: String? { nil }
  static var fresh: Bool { false }
  static var offline: Bool { false }
  static var filterDone: Bool { false }
  static var showWhy: Bool { false }
  static var textScale: Double? { nil }
  #endif
}
