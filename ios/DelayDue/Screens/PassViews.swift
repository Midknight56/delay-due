import SwiftUI

/// A boarding pass: the surface colour, radius 16 and a 1.5 point edge. The tail (the board's stub), when there is
/// one, sits under a dashed tear line with a notch at each end.
struct Pass<Top: View, Tail: View>: View {
  var edge: Color = T.p.line
  @ViewBuilder var top: () -> Top
  @ViewBuilder var tail: () -> Tail

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.none) {
      top().padding(.horizontal, T.space.choice).padding(.vertical, T.gap)
      if Tail.self != EmptyView.self {
        TearLine()
        tail().padding(.horizontal, T.space.choice).padding(.vertical, T.space.menu)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    // The edge goes under the content, so a notch covers it; the clip cuts each notch to a half circle.
    .background {
      RoundedRectangle(cornerRadius: T.radius.card).fill(T.p.surface)
        .overlay(RoundedRectangle(cornerRadius: T.radius.card).strokeBorder(edge, lineWidth: T.stroke.pass))
    }
    .clipShape(RoundedRectangle(cornerRadius: T.radius.card))
  }
}

extension Pass where Tail == EmptyView {
  init(edge: Color = T.p.line, @ViewBuilder top: @escaping () -> Top) {
    self.init(edge: edge, top: top, tail: { EmptyView() })
  }
}

/// The tear line: 2 point dashes across the pass, with half circle notches cut into each edge.
struct TearLine: View {
  var body: some View {
    ZStack {
      Line().stroke(T.p.line, style: StrokeStyle(lineWidth: T.stroke.edge, dash: T.stroke.dash))
        .frame(height: T.stroke.edge)
        .padding(.horizontal, T.size.notch / 2 + T.space.tight)
      HStack(spacing: T.space.none) {
        notch.offset(x: -T.size.notch / 2)
        Spacer(minLength: 0)
        notch.offset(x: T.size.notch / 2)
      }
    }
    .frame(height: T.size.notch)
    .accessibilityHidden(true)
  }

  private var notch: some View {
    Circle().fill(T.p.background)
      .overlay(Circle().strokeBorder(T.p.line, lineWidth: T.stroke.pass))
      .frame(width: T.size.notch, height: T.size.notch)
  }

  private struct Line: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
      var p = Path()
      p.move(to: CGPoint(x: rect.minX, y: rect.midY))
      p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
      return p
    }
  }
}

/// A field label on a pass, set in capitals (the words are the same).
struct PassLabel: View {
  var text: String

  var body: some View {
    Text(text.uppercased()).font(T.label).foregroundStyle(T.p.secondText).accessibilityLabel(text)
  }
}

/// How far a case step has got: a word goes with each mark, so colour is not the only sign.
enum StepMark { case done, waiting, notStarted }

/// The mark on the case line: a filled green check, an orange ring with "!", or an empty ring.
struct StepMarkView: View {
  var mark: StepMark

  var body: some View {
    ZStack {
      switch mark {
      case .done:
        Circle().fill(T.p.ok)
        SymbolIcon(T.icon.check, scale: T.iconSize.mark).foregroundStyle(T.p.surface)
      case .waiting:
        Circle().fill(T.p.surface).overlay(Circle().strokeBorder(T.p.accent, lineWidth: T.stroke.edge))
        SymbolIcon(T.icon.stepWaiting, scale: T.iconSize.mark).foregroundStyle(T.p.accentText)
      case .notStarted:
        Circle().fill(T.p.surface).overlay(Circle().strokeBorder(T.p.line, lineWidth: T.stroke.edge))
      }
    }
    .frame(width: T.size.mark, height: T.size.mark)
    .accessibilityHidden(true)
  }
}

/// Open and Done: outlined, the chosen one filled in ink with a check.
struct FilterButton: View {
  var title: String
  var chosen: Bool
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: T.space.snug) {
        if chosen { SymbolIcon(T.icon.check) }
        Text(title)
      }
      .font(T.button)
      .foregroundStyle(chosen ? T.p.background : T.p.text)
      .padding(.horizontal, T.gap).padding(.vertical, T.space.snug)
      .frame(maxWidth: .infinity, minHeight: T.size.field)
      .background(RoundedRectangle(cornerRadius: T.radius.button).fill(chosen ? T.p.text : T.p.surface))
      .overlay(RoundedRectangle(cornerRadius: T.radius.button).strokeBorder(chosen ? T.p.text : T.p.line, lineWidth: T.stroke.edge))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}
