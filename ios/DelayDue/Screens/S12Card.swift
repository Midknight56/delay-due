import SwiftUI

struct TariffCardScreen: View {
  @Environment(AppModel.self) private var app
  let id: String?
  let onBack: () -> Void

  var body: some View {
    ScreenFrame(title: S.t("card.title"), close: onBack, closeLabel: S.t("common.back")) {
      if let card = app.tariffCards.first(where: { $0.id == id }) {
        CardBox {
          VStack(alignment: .leading, spacing: T.space.tight) {
            SectionTitle(card.topic)
            Text(card.quote).font(T.body).foregroundStyle(T.p.text).textSelection(.enabled)
            Text(card.page.map { S.t("card.page", ["page": $0]) } ?? S.t("card.no_page"))
              .font(T.small).foregroundStyle(T.p.secondText)
          }
        }
      } else {
        Text(S.t("card.missing")).font(T.body).foregroundStyle(T.p.text)
      }
    }
  }
}
