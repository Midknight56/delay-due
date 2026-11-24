import SwiftUI

/// The top bar: the app mark with a line under it, the signal chip and the sync chip. Chips never cut their words:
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
    .padding(.vertical, T.space.snug)
    .background(T.p.background)
  }

  /// `fits`: on the one row layout the title keeps its full width, so that layout is skipped when it does not fit.
  /// On the stacked layouts the title has its own row and ends in an ellipsis when that row is too short.
  private func heading(fits: Bool) -> some View {
    HStack(spacing: T.pad) {
      VStack(spacing: T.space.none) {
        AppMark(size: T.size.markBar)
        Waterline(color: T.p.main, width: T.size.markBar)
      }
      let words = title ?? AppInfo.name
      let text = Text(words).font(T.bodyBold).foregroundStyle(T.p.text)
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
    HStack(spacing: T.space.cozy) { signalChip; syncChip }
  }

  private var signalChip: some View {
    ChipView(text: app.signalWords, kind: app.online ? .plain : .waiting, icon: app.online ? "wifi" : "wifi.slash")
      .fixedSize()
      .accessibilityIdentifier("bar.signal")
  }

  private var syncChip: some View {
    Button(action: openLedger) { ChipView(text: app.syncWords, kind: .plain, icon: T.icon.sync).fixedSize() }
      .buttonStyle(.plain).accessibilityLabel(S.t("chip.sync_label", ["status": app.syncWords]))
      .accessibilityIdentifier("bar.sync")
  }

  private var merged: some View {
    HStack(spacing: T.pad) {
      VStack(spacing: T.space.none) {
        AppMark(size: T.size.markBar)
        Waterline(color: T.p.main, width: T.size.markBar)
      }
      Text(AppInfo.shortName).font(T.bodyBold).foregroundStyle(T.p.text).lineLimit(2)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 0)
      Button(action: showStatus) {
        Image(systemName: app.online ? T.icon.sync : T.icon.offline).font(T.glyph.sync)
          .foregroundStyle(app.online ? T.p.text : T.p.waitingText).frame(width: T.size.touch, height: T.size.touch)
          .background(Capsule().fill(app.online ? T.p.raised : T.p.waiting))
      }
      .buttonStyle(.plain).accessibilityLabel("\(S.t("chip.status")): \(app.signalWords). \(app.syncWords).")
    }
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

/// The main tabs with labels and accessible names.
struct BottomBar: View {
  @Binding var tab: MainTab
  @Environment(\.dynamicTypeSize) private var textSize
  #if DEBUG
  @State private var labelFrames: [MainTab: CGRect] = [:]
  @State private var labelSizes: [MainTab: CGSize] = [:]
  #endif

  var body: some View {
    let layout = textSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: T.space.snug))
                                              : AnyLayout(VStackLayout(spacing: T.space.hair))
    HStack(spacing: T.space.none) {
      ForEach(MainTab.allCases) { t in
        let selected = tab == t
        let button = Button { tab = t } label: {
          VStack(spacing: T.space.hair) {
            layout {
              Image(systemName: t.icon).font(T.glyph.tab(selected: selected)).accessibilityHidden(true)
              let title = Text(t.title).font(T.smallBold)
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
            WaveShape().stroke(T.p.main, lineWidth: T.stroke.edge)
              .frame(width: T.size.tabWaveWidth, height: T.size.tabWaveHeight)
              .opacity(selected ? 1 : 0)
              .accessibilityHidden(true)
          }
          .foregroundStyle(selected ? T.p.text : T.p.secondText)
          .fixedSize()
          .frame(maxWidth: .infinity, minHeight: T.size.listRow)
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
    .padding(.horizontal, T.pad)
    .background {
      T.p.surface.ignoresSafeArea(.container, edges: .bottom)
    }
    .overlay(alignment: .top) {
      Rectangle().fill(T.p.line).frame(height: T.size.hairline).allowsHitTesting(false)
    }
  }
}
