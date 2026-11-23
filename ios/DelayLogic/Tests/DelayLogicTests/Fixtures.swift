import Foundation

enum Fixtures {
    static let shared: URL = {
        var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while folder.path != "/" {
            let shared = folder.appending(path: "shared", directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: shared.appending(path: "logic").path) {
                return shared
            }
            folder.deleteLastPathComponent()
        }
        preconditionFailure("Could not locate shared/logic above the tests")
    }()

    /// The golden file as plain JSON objects, so a case can hold null or a value of the wrong type on purpose.
    static func delayDue() throws -> [String: Any] {
        let data = try Data(contentsOf: shared.appending(path: "fixtures/logic/delay_due.json"))
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    static func cases(_ group: String) throws -> [[String: Any]] {
        try delayDue()[group] as? [[String: Any]] ?? []
    }
}

extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String? { self[key] as? String }
    func object(_ key: String) -> [String: Any]? { self[key] as? [String: Any] }
}
