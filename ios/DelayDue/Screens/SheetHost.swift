import SwiftUI

struct SheetHost: View {
  let sheet: Nav.Sheet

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
    }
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
