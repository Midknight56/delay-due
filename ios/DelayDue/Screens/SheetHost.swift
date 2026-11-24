import SwiftUI

struct SheetHost: View {
  let sheet: Nav.Sheet
  @Binding var writtenLetter: WrittenLetter?

  var body: some View {
    switch sheet {
    case .gate: GateScreen()
    case .preview: PreviewScreen()
    case .ledger: LedgerScreen()
    case .privacy: PrivacyScreen()
    case .about: AboutScreen()
    case .status: StatusSheet()
    case .account: AccountScreen()
    case .saveCopy: SaveCopyScreen()
    case .restore: RestoreScreen()
    case .older: OlderWorkspacesScreen()
    case .flight: FlightSheet()
    case .words: WordsSheet()
    case .verdict: VerdictSheet()
    case .evidence: EvidenceSheet()
    case .letter: LetterSheet(written: $writtenLetter)
    case .reminders: RemindersSheet()
    case .pack: PackHost()
    }
  }
}

/// S11 and S12 in one sheet: the pack, or one of its tariff cards with Back to the pack.
struct PackHost: View {
  @Environment(Nav.self) private var nav

  var body: some View {
    if let id = nav.cardId {
      TariffCardScreen(id: id) { nav.cardId = nil }
    } else {
      RulePackScreen(onBack: { nav.close() }, onCard: { nav.cardId = $0 })
    }
  }
}

/// The frame every case sheet shares: its title from the case block and Close.
struct CaseSheetFrame<Content: View>: View {
  let section: CaseSection
  @ViewBuilder var content: () -> Content
  @Environment(Nav.self) private var nav

  private var title: some View {
    Text(section.title).font(T.title).foregroundStyle(T.p.text)
      .accessibilityAddTraits(.isHeader).accessibilityIdentifier("sheet.title")
  }

  private var close: some View {
    Button(S.t("common.close")) { nav.close() }.buttonStyle(QuietButtonStyle())
  }

  var body: some View {
    VStack(spacing: T.space.none) {
      // The title keeps whole words: when it does not fit beside Close, Close moves to its own row under it.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: T.gap) {
          title.fixedSize()
          Spacer(minLength: 0)
          close
        }
        VStack(alignment: .leading, spacing: T.space.none) {
          title
          close
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.horizontal, T.edge)
      .padding(.top, T.pad)
      .frame(minHeight: T.size.titleRow)
      ScrollView {
        VStack(alignment: .leading, spacing: T.gap, content: content)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, T.edge)
          .padding(.bottom, T.edge)
      }
    }
    .background(T.p.background.ignoresSafeArea())
  }
}

enum Launcher {
  @MainActor static func apply(nav: Nav) {
    switch Launch.screen {
    case "S3": nav.tab = .home
    case "S19": nav.tab = .more
    case "S20": nav.sheet = .gate
    case "S21": nav.sheet = .preview
    case "S22": nav.sheet = .ledger
    case "S23": nav.sheet = .about
    case "S11": nav.sheet = .pack
    case "status": nav.sheet = .status
    case "account": nav.sheet = .account
    case "restore": nav.sheet = .restore
    case "older": nav.sheet = .older
    #if DEBUG
    case "privacy": nav.sheet = .privacy
    #endif
    default: break
    }
  }
}
