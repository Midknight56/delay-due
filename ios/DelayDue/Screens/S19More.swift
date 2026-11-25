import SwiftUI

/// A switch in the palette: a pill with a knob and the words On or Off, so colour is never the only sign.
struct PalSwitch: View {
  var title: String
  var line: String?
  @Binding var on: Bool
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    // At accessibility text sizes the switch sits under the words, so neither is squeezed into a narrow column.
    let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.space.snug))
                                              : AnyLayout(HStackLayout(spacing: T.gap))
    Button { on.toggle() } label: {
      layout {
        VStack(alignment: .leading, spacing: T.space.hair) {
          Text(title).font(T.bodyBold).foregroundStyle(T.p.text)
          if let line { Text(line).font(T.small).foregroundStyle(T.p.secondText).multilineTextAlignment(.leading) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        HStack(spacing: T.gap) {
          ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? T.p.deviceChip : T.p.raised).frame(width: T.size.toggleWidth, height: T.size.toggleHeight)
            Circle().fill(on ? T.p.deviceChipText : T.p.text).frame(width: T.size.toggleKnob, height: T.size.toggleKnob).padding(T.space.tight)
          }
          // The word keeps its whole width: a fixed column set Off one letter per line at the largest text.
          Text(S.t(on ? "common.on" : "common.off")).font(T.smallBold).foregroundStyle(T.p.text)
            .fixedSize().frame(minWidth: T.size.toggleLabel)
        }
      }
      .frame(minHeight: T.size.toggleRow)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(S.t(on ? "common.on" : "common.off"))
    .accessibilityAddTraits(.isButton)
  }
}

/// Workspace settings and account actions.
struct MoreScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @Environment(\.openURL) private var openURL
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var askEligibility = false
  @State private var askSync = false
  @State private var confirmDelete = false
  @State private var confirmDeleteAgain = false
  @State private var deleteStopped = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(S.t("tab.more")).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader).accessibilityIdentifier("more.title")
        GoogleLinkControls()
        link(S.t("more.model"), S.t(app.gateState == .ready ? "more.model_ready" : "more.model_not_ready"), icon: T.icon.model) { nav.sheet = .gate }
        link(S.t("pack.title"), "", icon: T.icon.rulePack) { nav.cardId = nil; nav.sheet = .pack }
        CardBox {
          VStack(alignment: .leading, spacing: T.pad) {
            PalSwitch(title: S.t("more.cloud"), line: app.cloudReason ?? (app.consent.cloudHelpOn ? nil : S.t("more.cloud_line_off")),
                      on: Binding(get: { app.consent.cloudHelpOn }, set: { cloud($0) }))
            Text(S.t("more.models", ["list": app.ai.modelNames.joined(separator: ", ")]))
              .font(T.moneyFine).foregroundStyle(T.p.secondText)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("more.models")
            Button(S.t("up.title")) { nav.sheet = .preview }.buttonStyle(.sandbagSecond)
          }
        }
        CardBox {
          PalSwitch(title: S.t("more.sync"), line: S.t("more.sync_line"),
                    on: Binding(get: { app.consent.syncOn }, set: { if $0 { askSync = true } else { app.setSync(false) } }))
        }
        link(S.t("more.ledger"), S.t("more.ledger_line"), icon: T.icon.ledger) { nav.sheet = .ledger }
        link(S.t("more.account"), app.syncWords, icon: T.icon.account) { nav.sheet = .account }
        link(S.t("more.copy"), S.t("more.copy_line"), icon: T.icon.saveCopy) { nav.sheet = .saveCopy }
        link(S.t("more.restore"), "", icon: T.icon.openCopy) { nav.sheet = .restore }
        link(S.t("more.older"), "", icon: T.icon.older) { nav.sheet = .older }
        Button(S.t("more.delete")) { confirmDelete = true }.buttonStyle(.sandbagDanger)
        link(S.t("more.privacy"), "", icon: T.icon.privacy) { if let url = AppInfo.privacyURL { openURL(url) } else { nav.sheet = .privacy } }
        link(S.t("more.about"), S.t("about.version", ["v": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"]), icon: T.icon.about) { nav.sheet = .about }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, T.edge)
      .padding(.bottom, T.edge)
    }
    .accessibilityIdentifier("more.scroll")
    .background(T.p.background)
    .sheet(isPresented: $askEligibility) { EligibilitySheet { askEligibility = false }.environment(app) }
    .sheet(isPresented: $askSync) { SyncSheet { askSync = false }.environment(app) }
    .alert(S.t("delete.step1"), isPresented: $confirmDelete) {
      Button(S.t("common.next"), role: .destructive) { confirmDeleteAgain = true }
      Button(S.t("common.cancel"), role: .cancel) {}
    } message: { Text(app.deleteScopeWords()) }
    // With a synced workspace and no signal, only the local copy can go (3.4).
    .alert(S.t("delete.step1"), isPresented: $confirmDeleteAgain) {
      if app.deleteNeedsSignal {
        Button(S.t("delete.local_only"), role: .destructive) { deleteNow(withCloud: false) }
      } else {
        Button(S.t("delete.go"), role: .destructive) { deleteNow() }
      }
      Button(S.t("common.keep"), role: .cancel) {}
    } message: { Text(app.deleteNeedsSignal ? S.t("delete.needs_signal") : S.t("delete.last_step")) }
    // The account part stopped (no signal or a failed step): the workspace and the sign in stay; Try again runs it again.
    .alert(S.t("delete.step1"), isPresented: $deleteStopped) {
      Button(S.t("common.retry"), role: .destructive) { deleteNow() }
      Button(S.t("common.cancel"), role: .cancel) {}
    } message: { Text(app.lastError ?? S.t("delete.failed")) }
  }

  private func deleteNow(withCloud: Bool = true) {
    Task {
      if await app.deleteMyData(withCloud: withCloud) { nav.tab = .home } else { deleteStopped = true }
    }
  }

  private func cloud(_ on: Bool) {
    if on, app.consent.adult != "yes" || app.consent.currentCountry == nil { askEligibility = true } else { app.setCloudHelp(on) }
  }

  private func link(_ title: String, _ sub: String, icon: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      // At most one line per word, shrinking a little first: a word too wide for the row ("workspaces" in a wide
      // face at 320 points) gets smaller instead of breaking.
      let words = VStack(alignment: .leading, spacing: T.space.hair) {
        Text(title).font(T.bodyBold).foregroundStyle(T.p.text)
          .lineLimit(title.split(separator: " ").count).minimumScaleFactor(T.wholeWordScale)
        if !sub.isEmpty {
          Text(sub).font(T.small).foregroundStyle(T.p.secondText)
            .lineLimit(sub.split(separator: " ").count).minimumScaleFactor(T.wholeWordScale)
        }
      }
      Group {
        // At accessibility sizes the icon and the arrow take a row above the words, so the words get the full width
        // (at 320 points beside them, "Ledger" broke to "Ledge r").
        if textSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: T.space.hair) {
            HStack {
              SymbolIcon(icon).foregroundStyle(T.p.text)
              Spacer()
              SymbolIcon(T.icon.chevronRight).foregroundStyle(T.p.secondText)
            }
            words.frame(maxWidth: .infinity, alignment: .leading)
          }
        } else {
          HStack(spacing: T.gap) {
            SymbolIcon(icon).foregroundStyle(T.p.text).frame(width: T.size.iconColumn)
            words
            Spacer()
            SymbolIcon(T.icon.chevronRight).foregroundStyle(T.p.secondText)
          }
        }
      }
      .padding(T.gap).frame(minHeight: T.size.listRow)
      .background(RoundedRectangle(cornerRadius: T.radius.card).fill(T.p.surface))
      .overlay(RoundedRectangle(cornerRadius: T.radius.card).stroke(T.p.line))
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("more.link.\(icon)")
  }
}

/// Two questions before cloud help turns on: "Are you 18 or older?" and "Where do you live?". They stay on the device.
struct EligibilitySheet: View {
  @Environment(AppModel.self) private var app
  var done: () -> Void
  @State private var adult: Bool?
  @State private var country: String?

  var body: some View {
    ScreenFrame(title: S.t("more.cloud"), close: done, closeLabel: S.t("common.cancel")) {
      Text(S.t("up.questions")).font(T.body).foregroundStyle(T.p.text)
      ChoiceRow(label: S.t("up.adult"), options: [(true, S.t("common.yes")), (false, S.t("common.no"))], selection: $adult).pointTarget("elig.adult")
      CountryMenu(country: $country).pointTarget("elig.country")
      if adult == false { ErrorLine(text: S.t("more.cloud_reason_age")) }
      if let c = country, !app.cloudCountries.contains(c) { ErrorLine(text: S.t("more.cloud_reason_country")) }
      MainButton(title: S.t("up.continue"), id: "elig.continue", why: adult == nil ? S.t("up.adult") : (country == nil ? S.t("up.pick_country") : nil),
                 fix: .point(adult == nil ? "elig.adult" : "elig.country")) {
        app.answerEligibility(adult: adult == true, country: country)
        if adult == true, let c = country, app.cloudCountries.contains(c) { app.setCloudHelp(true) }
        done()
      }
    }
    .onAppear { country = app.consent.currentCountry; adult = app.consent.adult == "yes" ? true : (app.consent.adult == "no" ? false : nil) }
  }
}

/// Shows the workspace that sync will send.
struct SyncSheet: View {
  @Environment(AppModel.self) private var app
  var done: () -> Void

  var body: some View {
    ScreenFrame(title: S.t("more.sync"), close: done, closeLabel: S.t("common.cancel")) {
      Text(S.t("more.sync_on_line")).font(T.body).foregroundStyle(T.p.text)
      SectionTitle(S.t("up.title"))
      CardBox {
        VStack(alignment: .leading, spacing: T.space.tight) {
          Text(S.t("up.sync_what")).font(T.small).foregroundStyle(T.p.text)
          if let workspace = app.workspace { Text(workspace.name).font(T.bodyBold).foregroundStyle(T.p.text) }
        }
      }
      Button(S.t("more.enable_sync")) { app.setSync(true); done() }.buttonStyle(.sandbag)
      Button(S.t("more.keep_local")) { done() }.buttonStyle(.sandbagSecond)
    }
  }
}

/// Status of the top bar at narrow widths: the signal and the sync, with a way into the ledger.
struct StatusSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav

  var body: some View {
    ScreenFrame(title: S.t("chip.status"), close: { nav.close() }) {
      HStack(spacing: T.gap) {
        ChipView(text: app.signalWords, kind: app.online ? .plain : .waiting, icon: app.online ? "wifi" : "wifi.slash")
        StatusChips.sync(app)
      }
      Text(S.t(app.online ? "more.signal_on" : "more.signal_off")).font(T.body).foregroundStyle(T.p.text)
      Button(S.t("more.ledger")) { nav.sheet = .ledger }.buttonStyle(.sandbag)
    }
  }
}

/// Account: provider, sync state, pending local work, and Link Google (HW-IOS-GAPS 2.4, Android ScreensMore account card).
struct AccountScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var outAsk = false

  var body: some View {
    ScreenFrame(title: S.t("more.account"), close: { nav.close() }, closeLabel: S.t("common.back")) {
      CardBox {
        VStack(alignment: .leading, spacing: T.space.snug) {
          row(S.t("more.sign_in"), S.t(app.accountKind == "not_signed" ? "more.not_signed" : "more.\(app.accountKind)"))
          row(S.t("up.tab_sync"), S.t(app.consent.syncOn ? "common.on" : "common.off"))
          row(S.t("chip.status"), app.syncWords)
          row(S.t("ledger.on_phone"), String(app.pendingSync + app.jobs.filter(\.isLive).count))
        }
      }
      GoogleLinkControls()
      if !outAsk {
        Button(S.t("more.sign_out")) { outAsk = true }.buttonStyle(.sandbagSecond).disabled(!app.signedIn).accessibilityIdentifier("more.sign_out")
      } else {
        // Web S19More: the number of changes not sent yet, then Sign out or Cancel.
        CardBox {
          VStack(alignment: .leading, spacing: T.space.snug) {
            if let warn = app.signOutWarning { Text(warn).font(T.body).foregroundStyle(T.p.text).accessibilityIdentifier("more.sign_out_warn") }
            HStack(spacing: T.space.snug) {
              Button(S.t("more.sign_out")) { Task { await app.signOutAccount(); outAsk = false } }
                .buttonStyle(.sandbagSecond).accessibilityIdentifier("more.sign_out_yes")
              Button(S.t("common.cancel")) { outAsk = false }.buttonStyle(.sandbag)
            }
          }
        }
      }
      Text(S.t("delete.none")).font(T.small).foregroundStyle(T.p.secondText)
    }
  }

  private func row(_ a: String, _ b: String) -> some View {
    HStack { Text(a).font(T.body).foregroundStyle(T.p.text); Spacer(); Text(b).font(T.bodyBold).foregroundStyle(T.p.text) }
  }
}

struct GoogleLinkControls: View {
  @Environment(AppModel.self) private var app
  @State private var result: LinkView?
  @State private var busy = false

  var body: some View {
    if app.accountKind != "google" {
      Button(S.t("more.link_google")) {
        busy = true
        Task {
          result = await app.linkGoogle()
          busy = false
        }
      }
      .buttonStyle(.sandbagSecond)
      .disabled(busy || !app.online || app.linker == nil)
      .accessibilityIdentifier("more.link_google")
    }
    switch result {
    case let .clash(theirs, saved)?:
      ClashCard(mine: app.workspace == nil ? 0 : 1, mineSaved: app.workspace?.updatedAt,
                theirs: theirs, theirSaved: saved, busy: busy,
                use: {
                  busy = true
                  Task {
                    result = await app.useAccountWorkspace() ? nil : .failed
                    busy = false
                  }
                },
                keep: { app.keepThisWorkspace(); result = nil })
    case let result?:
      LinkErrorLine(result: result)
    default:
      EmptyView()
    }
  }
}

struct LinkErrorLine: View {
  let result: LinkView

  var body: some View {
    if let key = result.lineKey {
      Text(S.t(key)).font(T.small).foregroundStyle(T.p.error).accessibilityIdentifier(key)
    }
  }
}

/// Creates and shares a workspace copy.
struct SaveCopyScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var url: URL?
  @State private var failed = false

  var body: some View {
    ScreenFrame(title: S.t("more.copy"), close: { nav.close() }, closeLabel: S.t("common.back")) {
      Text(S.t("more.copy_holds")).font(T.body).foregroundStyle(T.p.text)
      if failed { ErrorLine(text: S.t("export.failed")) }
      if let url {
        Label { Text(S.t("export.ready")) } icon: { SymbolIcon(T.icon.ready) }.font(T.bodyBold).foregroundStyle(T.p.text)
        ShareLink(item: url) { Label { Text(url.lastPathComponent).lineLimit(1) } icon: { SymbolIcon(T.icon.share) } }.buttonStyle(.sandbagSecond)
        Text(S.t("export.leaves")).font(T.small).foregroundStyle(T.p.secondText)
      } else {
        Button(S.t("export.make")) {
          app.log("save_copy_start", ["ok": .word("1")])
          url = app.makeArchive()
          failed = url == nil
          app.log("save_copy_end", ["ok": .word(url == nil ? "0" : "1")])
        }
        .buttonStyle(.sandbag)
      }
    }
  }
}

/// Keeps a validated copy in Older workspaces until it is opened.
struct RestoreScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var picking = false
  @State private var error: String?
  @State private var ready: (key: String, date: String, count: Int)?

  var body: some View {
    ScreenFrame(title: S.t("more.restore"), close: { nav.close() }, closeLabel: S.t("common.back")) {
      if let ready {
        Text(S.t("restore.ready", ["date": Dates.medium(ready.date), "n": ready.count])).font(T.body).foregroundStyle(T.p.text)
          .accessibilityIdentifier("restore.ready")
        OpenOlderButtons(key: ready.key, cancel: S.t("restore.keep"))
      } else {
        if let error { ErrorLine(text: error).accessibilityIdentifier("restore.error") }
        Button(S.t("more.restore")) { picking = true }.buttonStyle(.sandbag)
      }
    }
    .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { r in
      guard case let .success(url) = r else { return }
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      switch app.restore(from: url) {
      case let .ready(key, madeOn, _, count): error = nil; ready = (key, madeOn, count)
      case .failed(.tooBig): error = S.t("restore.too_big")
      case .failed(.bad): error = S.t("restore.bad")
      }
    }
  }
}

/// Workspaces kept on this device.
struct OlderWorkspacesScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var rows: [AppModel.OlderWorkspace] = []
  @State private var picked: AppModel.OlderWorkspace?

  var body: some View {
    ScreenFrame(title: S.t("more.older"), close: { nav.close() }, closeLabel: S.t("common.back")) {
      if let picked {
        VStack(alignment: .leading, spacing: T.space.tight) {
          Text(picked.name).font(T.bodyBold).foregroundStyle(T.p.text)
          Text(line(picked)).font(T.small).foregroundStyle(T.p.secondText)
        }
        OpenOlderButtons(key: picked.key, cancel: S.t("common.cancel")) { self.picked = nil }
      } else if rows.isEmpty {
        Text(S.t("more.copy_none")).font(T.small).foregroundStyle(T.p.secondText)
      } else {
        ForEach(rows) { r in
          Button { picked = r } label: {
            HStack {
              VStack(alignment: .leading, spacing: T.space.none) {
                Text(r.name).font(T.bodyBold).foregroundStyle(T.p.text)
                Text(line(r)).font(T.small).foregroundStyle(T.p.secondText)
              }
              Spacer()
              SymbolIcon(T.icon.chevronRight).foregroundStyle(T.p.secondText)
            }
            .frame(minHeight: T.size.touch)
            // The whole row takes the tap, the space between the name and the arrow too.
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain).accessibilityIdentifier("older.\(r.key)")
        }
      }
    }
    .onAppear { rows = app.olderWorkspaces() }
  }

  private func line(_ r: AppModel.OlderWorkspace) -> String { S.t("more.older_row", ["date": Dates.medium(String(r.date.prefix(10))), "n": r.count]) }
}

/// Opens the selected copy after saving the active workspace.
struct OpenOlderButtons: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let key: String
  let cancel: String
  var onCancel: (() -> Void)?
  @State private var failed = false

  var body: some View {
    Text(S.t("restore.kept")).font(T.small).foregroundStyle(T.p.secondText)
    if failed { ErrorLine(text: S.t("restore.bad")) }
    Button(S.t("restore.open")) {
      if app.openOlderWorkspace(key) { nav.close(); nav.tab = .home } else { failed = true }
    }
    .buttonStyle(.sandbag).accessibilityIdentifier("restore.open")
    Button(cancel) { if let onCancel { onCancel() } else { nav.close() } }.buttonStyle(.sandbagSecond)
  }
}

struct PrivacyScreen: View {
  @Environment(Nav.self) private var nav

  var body: some View {
    ScreenFrame(title: S.t("more.privacy"), close: { nav.close() }) {
      Text(S.t("privacy.local")).font(T.body).foregroundStyle(T.p.text)
    }
  }
}
