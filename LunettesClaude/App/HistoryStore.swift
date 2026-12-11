import Foundation
import Observation
import SwiftUI

/// Un échange gardé dans l'historique.
struct HistoryEntry: Codable, Identifiable, Hashable {
  var id = UUID()
  var date: Date
  var question: String
  var answer: String
  var persona: String
  var engine: String
  /// Petite vignette JPEG de ce que voyaient les lunettes.
  var thumbnail: Data?
}

/// L'historique des questions, enregistré sur le téléphone (rien ne part ailleurs).
@Observable
@MainActor
final class HistoryStore {
  private(set) var entries: [HistoryEntry] = []

  @ObservationIgnored private let fileURL: URL
  private static let maxEntries = 300

  init() {
    let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    fileURL = folder.appendingPathComponent("historique.json")
    if let data = try? Data(contentsOf: fileURL),
      let saved = try? JSONDecoder().decode([HistoryEntry].self, from: data)
    {
      entries = saved
    }
  }

  func add(_ entry: HistoryEntry) {
    entries.insert(entry, at: 0)
    if entries.count > Self.maxEntries {
      entries.removeLast(entries.count - Self.maxEntries)
    }
    save()
  }

  func delete(ids: [UUID]) {
    entries.removeAll { ids.contains($0.id) }
    save()
  }

  func clear() {
    entries = []
    save()
  }

  private func save() {
    guard let data = try? JSONEncoder().encode(entries) else { return }
    try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }
}
