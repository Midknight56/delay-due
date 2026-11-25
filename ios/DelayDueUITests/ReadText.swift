import Vision
import XCTest

/// The lines Vision reads inside an element's frame on the screen now: what a person sees, cut words included.
@MainActor
func readLines(_ element: XCUIElement, in app: XCUIApplication, within area: CGRect? = nil) throws -> [String] {
  let image = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage)
  let scale = CGFloat(image.width) / app.frame.width
  let frame = area.map { element.frame.intersection($0) } ?? element.frame
  guard !frame.isEmpty else { return [] }
  let crop = try XCTUnwrap(image.cropping(to: CGRect(x: frame.minX * scale, y: frame.minY * scale,
                                                     width: frame.width * scale, height: frame.height * scale).integral))
  let request = VNRecognizeTextRequest()
  request.usesLanguageCorrection = false
  request.recognitionLanguages = ["en-US"]
  try VNImageRequestHandler(cgImage: crop).perform([request])
  // Vision can return Cyrillic look alikes for Latin words ("а сору" for "a copy"), even set to English.
  let latin: [Character: Character] = ["а": "a", "с": "c", "е": "e", "о": "o", "р": "p", "у": "y", "х": "x",
                                       "А": "A", "С": "C", "Е": "E", "О": "O", "Р": "P", "Х": "X", "В": "B", "М": "M", "Т": "T"]
  return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    .map { String($0.map { latin[$0] ?? $0 }) }
}
