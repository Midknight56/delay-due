import Foundation
import SwiftUI
import Testing
import UIKit
@testable import DelayDue

/// The mark beside the app name is the app icon as a tile, as a home screen shows it: the icon fills a rounded square.
/// Before, the header drew the grid on the bar's own colour, with no tile.
@MainActor
struct AppTileTests {
  static let chrome = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "DelayDue/UI/Chrome.swift")

  @Test func theMarkIsAFilledTile() throws {
    let renderer = ImageRenderer(content: AppTile(size: 56))
    renderer.scale = 1
    let image = try #require(renderer.cgImage)
    let alpha = try Self.alpha(image)
    // The corner is outside the rounded tile; each edge middle is the tile's own colour.
    #expect(alpha(1, 1) < 0.1, "the corner is cut round")
    let w = image.width, h = image.height, e = 3
    for (x, y) in [(e, h / 2), (w - 1 - e, h / 2), (w / 2, e), (w / 2, h - 1 - e)] {
      #expect(alpha(x, y) > 0.9, "no tile at \(x),\(y) of \(w)x\(h)")
    }
  }

  @Test func theHeaderShowsTheTile() throws {
    let text = try String(contentsOf: Self.chrome, encoding: .utf8)
    #expect(text.contains("AppTile(size: T.size.markBar)"))
    #expect(!text.contains("AppMark(size: T.size.markBar)"))
  }

  /// Reads the alpha of one pixel, 0 to 1.
  static func alpha(_ image: CGImage) throws -> (Int, Int) -> Double {
    let w = image.width, h = image.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let context = try #require(CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                         space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let pixels = data
    return { x, y in Double(pixels[((h - 1 - y) * w + x) * 4 + 3]) / 255 }
  }
}
