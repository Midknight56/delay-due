import Foundation

public struct TariffQuote: Decodable, Equatable, Sendable {
    public let topic: String
    public let quote: String
    public let page: Int?

    public init(topic: String, quote: String, page: Int?) {
        self.topic = topic
        self.quote = quote
        self.page = page
    }
}

/// Keeps exact copies from the source and uses the quoted page if the same passage appears more than once.
public func checkTariffQuotes(_ text: String, _ rows: [TariffQuote], paged: Bool) -> (cards: [TariffQuote], dropped: Int) {
    let pages = paged ? text.components(separatedBy: "\u{c}") : [text]
    let cards = rows.compactMap { row -> TariffQuote? in
        let topic = row.topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !topic.isEmpty, !row.quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if paged, let page = row.page, (1...pages.count).contains(page),
           pages[page - 1].range(of: row.quote, options: .literal) != nil {
            return TariffQuote(topic: topic, quote: row.quote, page: page)
        }
        guard let index = pages.firstIndex(where: { $0.range(of: row.quote, options: .literal) != nil }) else { return nil }
        return TariffQuote(topic: topic, quote: row.quote, page: paged ? index + 1 : row.page)
    }
    return (cards, rows.count - cards.count)
}
