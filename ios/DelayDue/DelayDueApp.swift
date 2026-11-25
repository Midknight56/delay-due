import SwiftUI

@main
struct DelayDueApp: App {
  @State private var app: AppModel
  @State private var nav = Nav()

  init() {
    _ = S.table
    T.registerFonts()
    let model: AppModel
    if Launch.fresh {
      // Like a reinstall: the kit gives a new sign in, so forget the last run's owner too, or the new id reads as an
      // account switch that reloads the store in the middle of setup.
      UserDefaults.standard.removeObject(forKey: AppModel.ownerKey)
      let temp = FileManager.default.temporaryDirectory.appending(path: "delay-due-fresh-\(UUID().uuidString)")
      model = AppModel(folder: temp, online: !Launch.offline)
    } else {
      model = AppModel(online: !Launch.offline)
    }
    #if DEBUG
    if let out = Launch.value("-renderIcon") { Icon.render(to: out); exit(0) }
    if Launch.screen == "S2" { model.prefs.tourDone = true; model.savePrefs() }
    if Launch.seed { model.startWorkspace(name: S.nameHint, fields: WorkspaceSample.fields) }
    if Launch.seedCases { model.seedCases() }
    _app = State(initialValue: ShellTestScenario.launched?.prepare(model) ?? model)
    // -openCase <n> [-openSheet <sheet>]: start on the nth case (newest first), for the redesign pictures.
    if let n = Launch.value("-openCase").flatMap(Int.init), model.cases.indices.contains(n) {
      let start = Nav()
      start.caseId = model.cases[n].id
      start.sheet = Launch.value("-openSheet").flatMap(Nav.Sheet.init(rawValue:))
      _nav = State(initialValue: start)
    }
    #else
    _app = State(initialValue: model)
    #endif
  }

  var body: some Scene {
    WindowGroup {
      root
        .environment(app)
        .environment(nav)
        .preferredColorScheme(T.p.hasDark ? nil : .light)
        .tint(T.p.accent)
        .onOpenURL { GoogleSignInReturn.handle($0) }
        .sheet(isPresented: .constant(!app.syncConflicts.isEmpty)) {
          if let c = app.syncConflicts.first { ConflictSheet(change: c).environment(app) }
        }
    }
  }

  @ViewBuilder private var root: some View {
    #if DEBUG
    let view = Group {
      if let scenario = ShellTestScenario.launched {
        scenario.root(app: app)
      } else {
        RootView()
      }
    }
    if Launch.textScale != nil {
      view.dynamicTypeSize(.xxxLarge)
    } else {
      view
    }
    #else
    RootView()
    #endif
  }
}

/// An existing workspace always opens the main tabs.
struct RootView: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var launched = false
  @State private var writtenLetter: WrittenLetter?

  var body: some View {
    @Bindable var nav = nav
    Group {
      if app.storeUnreadable {
        // A damaged or locked file: say so and save nothing until it reads (never start empty over it).
        VStack(alignment: .leading, spacing: T.gap) {
          ErrorLine(text: S.t("err.load"))
          Button(S.t("common.retry")) { app.retryLoad() }.buttonStyle(.sandbag).accessibilityIdentifier("store-retry")
        }
        .padding(T.pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(T.p.background)
      } else if let workspace = app.workspace {
        MainTabs(workspace: workspace)
      } else if !app.prefs.tourDone {
        TourScreen { app.finishTour(skipped: $0) }
      } else {
        SetupScreen { nav.tab = .home }
      }
    }
    .background(T.p.background.ignoresSafeArea())
    .frame(maxWidth: Launch.value("-width").flatMap(Double.init).map { CGFloat($0) } ?? .infinity)
    .fullScreenCover(item: $nav.sheet) { sheet in
      SheetHost(sheet: sheet, writtenLetter: $writtenLetter)
        .environment(app).environment(nav)
        .preferredColorScheme(T.p.hasDark ? nil : .light)
        .tint(T.p.accent)
    }
    .onChange(of: nav.caseId) { writtenLetter = nil }
    .onChange(of: app.workspace?.createdAt) { writtenLetter = nil }
    .onChange(of: app.defaults.string(forKey: AppModel.ownerKey)) { writtenLetter = nil }
    .onChange(of: app.accountSwitching) { if app.accountSwitching { writtenLetter = nil } }
    .onAppear {
      guard !launched else { return }
      launched = true
      Launcher.apply(nav: nav)
    }
    .task {
      await app.registerCaseJobs()
      await app.registerTariffJobs()
    }
  }
}

struct MainTabs: View {
  let workspace: Workspace
  @Environment(Nav.self) private var nav

  var body: some View {
    @Bindable var nav = nav
    let showsTopBar = nav.tab != .home || nav.caseId == nil
    VStack(spacing: T.space.none) {
      // A case brings its own header with Back and the chips; the tab bar stays.
      if showsTopBar {
        TopBar(title: workspace.name, showStatus: { nav.sheet = .status }, openLedger: { nav.sheet = .ledger })
      }
      ZStack {
        switch nav.tab {
        case .home:
          if let id = nav.caseId { CaseScreen(caseId: id) } else { HomeScreen(workspace: workspace) }
        case .more: MoreScreen()
        }
      }
      .padding(.top, showsTopBar ? T.gap : T.space.none)
      BottomBar(tab: $nav.tab)
        .layoutPriority(1)
    }
    .background(T.p.background.ignoresSafeArea())
  }
}
