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

/// The frame every case sheet shares: Close and the chips in row 1, the title from the case block, and an optional
/// pinned action under the scrolling part.
struct CaseSheetFrame<Content: View, Pinned: View>: View {
  let section: CaseSection
  @ViewBuilder var content: () -> Content
  @ViewBuilder var pinned: () -> Pinned
  @Environment(Nav.self) private var nav

  var body: some View {
    VStack(spacing: T.space.none) {
      Header(title: section.title, titleID: "sheet.title") {
        Button { nav.close() } label: { BackLabel(text: S.t("common.close"), icon: T.icon.close) }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: T.gap, content: content)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, T.edge)
          .padding(.bottom, T.edge)
      }
      if Pinned.self != EmptyView.self {
        pinned()
          .padding(.horizontal, T.edge).padding(.vertical, T.gap)
          .frame(maxWidth: .infinity)
          .background(T.p.background)
          .overlay(alignment: .top) { Rectangle().fill(T.p.hair).frame(height: T.stroke.hairline) }
      }
    }
    .background(T.p.background.ignoresSafeArea())
  }
}

extension CaseSheetFrame where Pinned == EmptyView {
  init(section: CaseSection, @ViewBuilder content: @escaping () -> Content) {
    self.init(section: section, content: content, pinned: { EmptyView() })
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
