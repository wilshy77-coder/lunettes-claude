import Foundation
import UIKit
import Vision

/// Analyse une photo directement sur l'iPhone (texte + objets) pour Apple Intelligence,
/// qui ne sait pas regarder une image tout seul.
enum ImageInsight {
  static func describe(_ jpeg: Data) async -> String {
    await Task.detached(priority: .userInitiated) {
      analyze(jpeg)
    }.value
  }

  nonisolated private static func analyze(_ jpeg: Data) -> String {
    guard let cgImage = UIImage(data: jpeg)?.cgImage else { return "" }

    let textRequest = VNRecognizeTextRequest()
    textRequest.recognitionLevel = .accurate
    textRequest.recognitionLanguages = ["fr-FR", "en-US", "es-ES", "de-DE", "it-IT"]
    textRequest.usesLanguageCorrection = true

    let classifyRequest = VNClassifyImageRequest()

    let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up)
    try? handler.perform([textRequest, classifyRequest])

    let lines = (textRequest.results ?? [])
      .compactMap { $0.topCandidates(1).first?.string }
      .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    let labels = (classifyRequest.results ?? [])
      .filter { $0.confidence > 0.25 }
      .prefix(8)
      .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }

    var parts: [String] = []
    if !labels.isEmpty {
      parts.append("Objets ou scène reconnus (en anglais) : " + labels.joined(separator: ", ") + ".")
    }
    if !lines.isEmpty {
      let text = lines.joined(separator: "\n")
      parts.append("Texte lu sur l'image :\n" + String(text.prefix(2500)))
    }
    if parts.isEmpty {
      parts.append("Rien de clair n'a été reconnu sur l'image (elle est peut-être floue ou sombre).")
    }
    return parts.joined(separator: "\n")
  }
}
