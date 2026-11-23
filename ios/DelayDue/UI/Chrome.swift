import SwiftUI

/// The top bar: the app mark with a line under it, the signal chip and the sync chip. Chips never cut their words:
/// when the title and both chips do not fit on one row, the chips move to their own row under the title. Only when
/// even that row does not fit (very large text) do the chips merge into one status button that opens a status sheet.
struct TopBar: View {
  @Environment(AppModel.self) private var app
  var title: String?
  var showStatus: () -> Void
  var openLedger: () -> Void

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: T.pad) {
        heading
        Spacer(minLength: 0)
        chips
      }
      VStack(alignment: .leading, spacing: T.space.snug) {
        heading
        chips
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

  private var heading: some View {
    HStack(spacing: T.pad) {
      VStack(spacing: T.space.none) {
        AppMark(size: T.size.markBar)
        Waterline(color: T.p.main, width: T.size.markBar)
      }
      Text(title ?? AppInfo.name).font(T.bodyBold).foregroundStyle(T.p.text).fixedSize()
        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("bar.title")
    }
  }

  private var chips: some View {
    HStack(spacing: T.space.cozy) {
      ChipView(text: app.signalWords, kind: app.online ? .plain : .waiting, icon: app.online ? "wifi" : "wifi.slash")
        .fixedSize()
        .accessibilityIdentifier("bar.signal")
      Button(action: openLedger) { ChipView(text: app.syncWords, kind: .plain, icon: T.icon.sync).fixedSize() }
        .buttonStyle(.plain).accessibilityLabel(S.t("chip.sync_label", ["status": app.syncWords]))
        .accessibilityIdentifier("bar.sync")
    }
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

  var body: some View {
    HStack(spacing: T.space.none) {
      ForEach(MainTab.allCases) { t in
        Button { tab = t } label: {
          VStack(spacing: T.space.hair) {
            Image(systemName: t.icon).font(T.glyph.tab(selected: tab == t))
            Text(t.title).font(T.smallBold)
            if tab == t { WaveShape().stroke(T.p.main, lineWidth: T.stroke.edge).frame(width: T.size.tabWaveWidth, height: T.size.tabWaveHeight) } else { Color.clear.frame(width: T.size.tabWaveWidth, height: T.size.tabWaveHeight) }
          }
          .foregroundStyle(tab == t ? T.p.text : T.p.secondText)
          .frame(maxWidth: .infinity, minHeight: T.size.listRow)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityIdentifier("tab.\(t.rawValue)")
        .accessibilityAddTraits(tab == t ? .isSelected : [])
      }
    }
    .padding(.horizontal, T.pad)
    .background(T.p.surface.overlay(alignment: .top) { Rectangle().fill(T.p.line).frame(height: T.size.hairline) }.ignoresSafeArea(edges: .bottom))
  }
}
