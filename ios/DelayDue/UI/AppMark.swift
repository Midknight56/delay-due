import SwiftUI
import UIKit

struct AppMark: View {
  var size: CGFloat
  var background: Color?
  var line: Color = T.p.main
  var ink: Color = T.p.text
  var square = false

  var body: some View {
    Canvas { context, frame in
      let edge = frame.width
      if let background {
        let rect = CGRect(origin: .zero, size: frame)
        context.fill(Path(roundedRect: rect, cornerRadius: square ? 0 : edge * 0.22), with: .color(background))
      }
      for row in 0..<2 {
        for column in 0..<2 {
          let rect = CGRect(x: edge * (0.21 + 0.32 * CGFloat(column)), y: edge * (0.21 + 0.32 * CGFloat(row)),
                            width: edge * 0.26, height: edge * 0.26)
          let cell = Path(roundedRect: rect, cornerRadius: edge * 0.055)
          context.fill(cell, with: .color(row == 0 && column == 0 ? line : ink))
        }
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// The mark beside the app name: the app icon as a tile, as a home screen shows it. An app with an AppMark image set
/// (tools/app_mark.py, from its icon SVG) shows its own icon; without one the kit grid shows on the icon's colours.
struct AppTile: View {
  var size: CGFloat

  var body: some View {
    Group {
      if let image = UIImage(named: "AppMark") {
        Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
      } else {
        AppMark(size: size, background: Theme.light.background, line: Theme.light.main, ink: Theme.light.text, square: true)
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    .accessibilityHidden(true)
  }
}
