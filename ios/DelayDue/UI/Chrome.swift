import SwiftUI

/// Row 1 of the header on a tab screen: the app mark and name at the left, the signal chip and the sync chip at the
/// right (padding 6 16 0). The screen's own large title is row 2. Chips never cut their words:
/// when the title and both chips do not fit on one row, the chips move to their own row under the title, and when the
/// two chips do not fit side by side, each takes its own row. A title too long for its row ends in an ellipsis (its
/// full text stays the accessible label). Only when even one chip does not fit (very large text) do the chips merge
/// into one status button that opens a status sheet.
struct TopBar: View {
  @Environment(AppModel.self) private var app
  var title: String?
  var showStatus: () -> Void
  var openLedger: () -> Void
  #if DEBUG
  @State private var titleHeights = (needed: CGFloat(0), shown: CGFloat(0))
  #endif

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: T.pad) {
        heading(fits: true)
        Spacer(minLength: 0)
        chips
      }
      VStack(alignment: .leading, spacing: T.space.snug) {
        heading(fits: false)
        chips
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: T.space.snug) {
        heading(fits: false)
        VStack(alignment: .leading, spacing: T.space.snug) { signalChip; syncChip }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      merged
    }
    .frame(minHeight: T.size.touch)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, T.edge)
    .padding(.top, T.space.snug)
    .modifier(WindowControlClearance())
    .background(T.p.background)
  }

  /// `fits`: on the one row layout the title keeps its full width, so that layout is skipped when it does not fit.
  /// On the stacked layouts the title has its own row and ends in an ellipsis when that row is too short.
  private func heading(fits: Bool) -> some View {
    HStack(spacing: T.pad) {
      AppTile(size: T.size.markBar)
      let words = title ?? AppInfo.name
      let text = Text(words).font(T.label).foregroundStyle(T.p.text)
      // On its own row the name wraps to a second line at large text sizes; only a longer name ends in an ellipsis.
      titleProbe(text.lineLimit(fits ? 1 : 2).truncationMode(.tail), whole: text)
        .fixedSize(horizontal: fits, vertical: false)
        // ViewThatFits measures ideal widths: a title that may end in an ellipsis asks for none, then takes the row.
        .frame(minWidth: 0, idealWidth: fits ? nil : 0, maxWidth: fits ? nil : .infinity, alignment: .leading)
        .accessibilityLabel(words)
        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("bar.title")
    }
  }

  /// In the 320 point test scenario the title reports the height the whole name needs and the height it got, so the
  /// UI test can tell a wrapped name from a cut one. Elsewhere it is the title alone.
  @ViewBuilder
  private func titleProbe(_ shown: some View, whole: Text) -> some View {
    #if DEBUG
    if ShellTestScenario.launched == .tabLayout {
      shown
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeights.shown = $0 }
        .background(alignment: .topLeading) {
          whole.fixedSize(horizontal: false, vertical: true).hidden()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeights.needed = $0 }
        }
        .accessibilityValue("\(titleHeights.needed) \(titleHeights.shown)")
    } else {
      shown
    }
    #else
    shown
    #endif
  }

  private var chips: some View {
    HStack(spacing: T.gap) { signalChip; syncChip }
  }

  private var signalChip: some View { StatusChips.signal(app).accessibilityIdentifier("bar.signal") }

  private var syncChip: some View {
    Button(action: openLedger) { StatusChips.sync(app) }
      .buttonStyle(.plain).accessibilityLabel(S.t("chip.sync_label", ["status": app.syncWords]))
      .accessibilityIdentifier("bar.sync")
  }

  private var merged: some View {
    HStack(spacing: T.pad) {
      AppTile(size: T.size.markBar)
      Text(AppInfo.shortName).font(T.label).foregroundStyle(T.p.text).lineLimit(2)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 0)
      Button(action: showStatus) {
        SymbolIcon(app.online ? T.icon.sync : T.icon.offline)
          .foregroundStyle(app.online ? T.p.text : T.p.waitingText).frame(width: T.size.touch, height: T.size.touch)
          .background(Capsule().fill(app.online ? T.p.raised : T.p.waiting))
      }
      .buttonStyle(.plain).accessibilityLabel("\(S.t("chip.status")): \(app.signalWords). \(app.syncWords).")
    }
  }
}

/// The two status chips (signal, sync) with an icon and a word each. The tab header makes sync a button to the ledger;
/// a task screen shows both as words only, so a tap cannot leave a half filled form.
enum StatusChips {
  static func signal(_ app: AppModel) -> some View {
    ChipView(text: app.signalWords, kind: app.online ? .plain : .waiting, icon: app.online ? T.icon.online : T.icon.offline)
      .fixedSize()
  }

  static func sync(_ app: AppModel) -> some View {
    let icon = switch app.syncState {
    case .savedHere: T.icon.checked
    case .synced: T.icon.synced
    case .waiting: T.icon.waiting
    }
    return ChipView(text: app.syncWords, kind: .plain, icon: icon).fixedSize()
  }
}

/// The two row header of a task or sheet screen: row 1 holds `lead` (Back or Close) at the left and the status chips
/// at the right (padding 6 16 0, the chips wrap under `lead` when there is no space); row 2 is the large title.
struct Header<Lead: View>: View {
  var title: String
  var titleID: String?
  /// Row 1 (lead and chips). A tab screen leaves it out: the tab header above already has the chips.
  var row1 = true
  @ViewBuilder var lead: () -> Lead
  @Environment(AppModel.self) private var app: AppModel?

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap) {
      if row1 { row }
      Text(title).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(titleID ?? "")
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, T.gap)
    }
    .padding(.horizontal, T.edge)
    .modifier(WindowControlClearance())
  }

  private var row: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: T.gap) { lead(); Spacer(minLength: 0); chips }
      VStack(alignment: .leading, spacing: T.space.none) { lead(); chips }
      VStack(alignment: .leading, spacing: T.space.none) {
        lead()
        if let app { StatusChips.signal(app); StatusChips.sync(app) }
      }
    }
    .frame(maxWidth: .infinity, minHeight: T.size.touch, alignment: .leading)
    .padding(.top, T.space.snug)
  }

  @ViewBuilder private var chips: some View {
    if let app { HStack(spacing: T.gap) { StatusChips.signal(app); StatusChips.sync(app) } }
  }
}

/// Reserve space above the header when the system extends the leading corner for window controls.
private struct WindowControlClearance: ViewModifier {
  @State private var topInset: CGFloat = 0
  private static let mayMove = !ProcessInfo.processInfo.isiOSAppOnMac

  func body(content: Content) -> some View {
    if Self.mayMove { cleared(content) } else { content }
  }

  private func cleared(_ content: Content) -> some View {
    let existingTopPadding = T.space.snug
    // In the portrait iPad window, the 90-point corner region extends about 10 points past the visible pill.
    let cornerBottomAllowance: CGFloat = 8
    return content
      .padding(.top, topInset)
      .onGeometryChange(for: CGFloat.self) { geometry in
        let corners = geometry.containerCornerInsets
        // The controls extend the leading corner beyond the opposite corner's radius.
        guard corners.topLeading.width > corners.topTrailing.width else { return 0 }
        // The outer header's origin already includes the safe area, and both rows have their own top padding.
        let rowTop = geometry.frame(in: .global).minY + existingTopPadding
        return max(0, corners.topLeading.height - cornerBottomAllowance - rowTop)
      } action: { topInset = $0 }
  }
}

/// "Back" or "Close" with the back arrow, for row 1 of the header.
struct BackLabel: View {
  var text: String
  var icon = T.icon.back

  var body: some View {
    HStack(spacing: T.space.tight) {
      SymbolIcon(icon)
      Text(text).font(T.button)
    }
    .foregroundStyle(T.p.text)
  }
}

enum MainTab: String, CaseIterable, Identifiable {
  case home, more
  var id: String { rawValue }

  var title: String { S.t("tab.\(rawValue.lowercased())") }

  var icon: String {
    switch self {
    case .home: T.icon.tabHome
    case .more: T.icon.tabMore
    }
  }
}

/// The tab bar: icon over label, each tab at least 52 high, in columns at least 60 wide (both grow with the text size)
/// with gaps 4 and 12. All tabs sit in one row when they fit and fold to fewer columns when they do not. The active tab
/// has the filled icon, a heavier label and the raised fill.
struct BottomBar: View {
  @Binding var tab: MainTab
  @ScaledMetric(relativeTo: .caption) private var column = T.size.tabColumn
  @ScaledMetric(relativeTo: .caption) private var height = T.size.tab
  #if DEBUG
  @State private var labelFrames: [MainTab: CGRect] = [:]
  @State private var labelSizes: [MainTab: CGSize] = [:]
  #endif

  var body: some View {
    TabGrid(minColumn: TabGrid.column(column), rowGap: T.space.tight, columnGap: T.gap) {
      ForEach(MainTab.allCases) { t in
        let selected = tab == t
        let button = Button { tab = t } label: {
          VStack(spacing: T.space.hair) {
            SymbolIcon(t.icon, filled: selected)
            let title = Text(t.title).font(T.tab(selected: selected)).multilineTextAlignment(.center)
            let label = title.fixedSize()
            #if DEBUG
            if ShellTestScenario.launched == .tabLayout {
              label
                .onGeometryChange(for: CGRect.self) { proxy in
                  proxy.frame(in: .named(t))
                } action: { labelFrames[t] = $0 }
                .background {
                  title.fixedSize().hidden()
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { labelSizes[t] = $0 }
                }
            } else {
              label
            }
            #else
            label
            #endif
          }
          .foregroundStyle(selected ? T.p.text : T.p.secondText)
          .padding(T.space.tight)
          .frame(maxWidth: .infinity, minHeight: min(max(height, T.size.tab), T.size.tab * 2))
          .background(RoundedRectangle(cornerRadius: T.radius.tab).fill(selected ? T.p.raised : .clear))
          .contentShape(Rectangle())
          .coordinateSpace(name: t)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityIdentifier("tab.\(t.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        #if DEBUG
        // Give the UI test the rendered label bounds without adding a second VoiceOver stop.
        if ShellTestScenario.launched == .tabLayout, let frame = labelFrames[t], let size = labelSizes[t] {
          button.accessibilityValue("\(frame.minX) \(frame.minY) \(frame.width) \(frame.height) \(size.width) \(size.height)")
        } else {
          button
        }
        #else
        button
        #endif
      }
    }
    .padding(.horizontal, T.edge)
    .padding(.top, T.space.snug)
    .background {
      T.p.surface.ignoresSafeArea(.container, edges: .bottom)
    }
    .overlay(alignment: .top) {
      Rectangle().fill(T.p.hair).frame(height: T.size.hairline).allowsHitTesting(false)
    }
  }
}

/// `repeat(auto-fit, minmax(minColumn, 1fr))`: as many equal columns as fit at `minColumn` or wider, never more
/// columns than items. Each row is as high as its tallest item, and every item is stretched to that height.
struct TabGrid: Layout {
  var minColumn: CGFloat
  var rowGap: CGFloat
  var columnGap: CGFloat

  /// The design scales to 200% text; past that the column stops growing, so the tabs keep two columns at 320 points.
  @MainActor static func column(_ scaled: CGFloat) -> CGFloat { min(scaled, T.size.tabColumn * 2) }

  static func columns(width: CGFloat, count: Int, minColumn: CGFloat, gap: CGFloat) -> Int {
    guard count > 0, width.isFinite else { return max(count, 1) }
    return max(1, min(count, Int((width + gap) / (minColumn + gap))))
  }

  private func rows(_ width: CGFloat, _ subviews: Subviews) -> (cols: Int, cell: CGFloat, heights: [CGFloat]) {
    let cols = Self.columns(width: width, count: subviews.count, minColumn: minColumn, gap: columnGap)
    let cell = width.isFinite ? (width - columnGap * CGFloat(cols - 1)) / CGFloat(cols) : minColumn
    var heights: [CGFloat] = []
    for start in stride(from: 0, to: subviews.count, by: cols) {
      let row = subviews[start..<min(start + cols, subviews.count)]
      heights.append(row.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }.max() ?? 0)
    }
    return (cols, cell, heights)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? minColumn * CGFloat(subviews.count) + columnGap * CGFloat(max(subviews.count - 1, 0))
    let r = rows(width, subviews)
    return CGSize(width: width, height: r.heights.reduce(0, +) + rowGap * CGFloat(max(r.heights.count - 1, 0)))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let r = rows(bounds.width, subviews)
    var y = bounds.minY
    for (index, view) in subviews.enumerated() {
      let row = index / r.cols, col = index % r.cols
      if col == 0 && row > 0 { y += r.heights[row - 1] + rowGap }
      let x = bounds.minX + CGFloat(col) * (r.cell + columnGap)
      view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: r.cell, height: r.heights[row]))
    }
  }
}
