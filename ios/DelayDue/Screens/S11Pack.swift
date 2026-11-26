import SwiftUI
import UniformTypeIdentifiers

struct RulePackScreen: View {
  @Environment(AppModel.self) private var app
  let onBack: () -> Void
  let onCard: (String) -> Void

  @State private var opened = false
  @State private var importing = false
  @State private var loading = false
  @State private var file: TariffFile?
  @State private var review: AppModel.TariffReview?
  @State private var error: String?

  var body: some View {
    ScreenFrame(title: S.t("pack.title"), close: onBack, closeLabel: S.t("common.back")) {
      let pack = CaseTables.pack
      CardBox {
        VStack(alignment: .leading, spacing: T.space.tight) {
          SectionTitle(pack.name)
          Text(S.t("pack.version", ["version": pack.version])).font(T.body).foregroundStyle(T.p.text)
        }
      }
      Button(S.t("pack.load")) { opened.toggle() }.buttonStyle(.sandbagSecond).disabled(loading)
      if opened {
        Button(S.t("pack.file")) { importing = true }.buttonStyle(.sandbagSecond).disabled(loading)
        if let file { Text(file.sourceName).font(T.small).foregroundStyle(T.p.secondText) }
        MainButton(title: S.t("pack.review"), id: "pack.review", held: file == nil || loading) { openReview() }
      }
      if let error { ErrorLine(text: S.t(error)) }
      status
      let cards = app.tariffCards
      if !cards.isEmpty {
        SectionTitle(S.t("pack.cards"))
        ForEach(cards) { card in
          Button(card.topic) { onCard(card.id) }.buttonStyle(.sandbagSecond)
        }
      }
      ForEach(pack.rules, id: \.id) { rule in
        CardBox {
          VStack(alignment: .leading, spacing: T.space.tight) {
            // Not a SectionTitle: its capitals would turn 19(1)(a)(i) into 19(1)(A)(I), a different citation.
            Text(S.t("pack.section", ["section": rule.section])).font(T.smallBold).foregroundStyle(T.p.secondText)
              .accessibilityAddTraits(.isHeader)
            ForEach(rule.quotes.indices, id: \.self) { index in
              Text(rule.quotes[index]).font(T.body).foregroundStyle(T.p.text).textSelection(.enabled)
            }
            if let url = URL(string: rule.source), let host = url.host() {
              Link(host, destination: url).buttonStyle(.sandbagSecond)
            }
            Text(S.t("pack.read_date", ["date": Dates.medium(rule.readDate)])).font(T.small).foregroundStyle(T.p.secondText)
          }
        }
      }
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .pdf], onCompletion: load)
    .sheet(item: $review) { review in
      TariffSendScreen(review: review, onBack: { self.review = nil }) { send(review) }
    }
  }

  @ViewBuilder private var status: some View {
    if let job = app.tariffJob {
      if job.isLive {
        Text(app.credentialWaitLines[job.id] ?? S.t("pack.queued")).font(T.body).foregroundStyle(T.p.text)
      } else if job.status == .failed || job.status == .blocked {
        ErrorLine(text: S.t("pack.failed"))
      }
    }
    if let result = app.tariffResult {
      if result.dropped > 0 {
        Text(S.t(result.dropped == 1 ? "pack.dropped_one" : "pack.dropped_many", ["n": result.dropped]))
          .font(T.body).foregroundStyle(T.p.text)
      }
      if result.kept == 0 {
        Text(S.t("pack.no_cards")).font(T.body).foregroundStyle(T.p.text)
      }
    }
  }

  private func load(_ result: Result<URL, any Error>) {
    guard let url = try? result.get() else {
      file = nil
      error = "pack.bad_file"
      return
    }
    loading = true
    file = nil
    error = nil
    Task {
      file = await Task.detached { try? TariffFile.read(url) }.value
      if file == nil { error = "pack.bad_file" }
      loading = false
    }
  }

  private func openReview() {
    guard let file, let preview = app.tariffReview(file) else {
      error = "pack.bad_file"
      return
    }
    error = nil
    review = preview
  }

  private func send(_ review: AppModel.TariffReview) {
    self.review = nil
    loading = true
    Task {
      if await app.queueTariff(review) {
        self.file = nil
        opened = false
      } else {
        error = "pack.failed"
      }
      loading = false
    }
  }
}

private struct TariffSendScreen: View {
  @Environment(AppModel.self) private var app
  let review: AppModel.TariffReview
  let onBack: () -> Void
  let onSend: () -> Void
  @State private var saveFailed = false

  var body: some View {
    let request = review.request
    ScreenFrame(title: S.t("up.title"), close: onBack, closeLabel: S.t("up.not_now")) {
      Text(request.title).font(T.bodyBold).foregroundStyle(T.p.text)
      ChipView(text: Bytes.text(request.text.utf8.count))
      SectionTitle(S.t("up.text_exact"))
      Text(request.text).font(T.body).foregroundStyle(T.p.text).textSelection(.enabled)
      if saveFailed { ErrorLine(text: S.t("up.save_failed")) }
    } bar: {
      MainButton(title: S.t(app.online ? "up.send" : "pack.send_when_online"), id: "pack.send",
                 why: app.tariffBlock(review)) {
        if app.recordTariffSend(review) { onSend() } else { saveFailed = true }
      }
      .padding(T.edge)
    }
  }
}
