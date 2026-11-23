import SwiftUI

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
