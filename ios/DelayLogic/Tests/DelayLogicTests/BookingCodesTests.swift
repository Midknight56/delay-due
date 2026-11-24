import Foundation
import Testing
@testable import DelayLogic

/// shared/fixtures/logic/booking_codes.json through the notice scrub, as web and Android replay it: a line with a 6
/// character booking code never leaves the phone, flight numbers pass, and only common capital words pass in capitals.
struct BookingCodesTests {
    struct Line: Decodable { let line: String; let removed: Bool }
    struct File: Decodable { let cases: [Line] }

    @Test func everySharedLineIsKeptOrRemovedAsWebAndAndroidDo() throws {
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: Fixtures.shared.appending(path: "fixtures/logic/booking_codes.json")))
        let codes = try PersonalCode.load(shared: Fixtures.shared)
        let caps = try PersonalCode.capsWords(shared: Fixtures.shared)
        #expect(file.cases.count == 19)
        for item in file.cases {
            let kept = scrubNotice(item.line, bookingRef: nil, names: [], codes: codes, capsWords: caps)
            #expect(kept.isEmpty == item.removed, "\(item.line)")
        }
    }
}
