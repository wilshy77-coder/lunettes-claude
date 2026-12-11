import AppIntents
import MWDATCore
import SwiftUI

@main
struct LunettesClaudeApp: App {
  @State private var glasses: GlassesManager
  @State private var assistant: Assistant

  init() {
    do {
      try Wearables.configure()
    } catch {
      NSLog("[LunettesClaude] Impossible d'initialiser le kit Meta : \(error.localizedDescription)")
    }
    let glasses = GlassesManager()
    _glasses = State(wrappedValue: glasses)
    _assistant = State(wrappedValue: Assistant(glasses: glasses))
  }

  var body: some Scene {
    WindowGroup {
      ContentView(glasses: glasses, assistant: assistant)
        .preferredColorScheme(.dark)
        // Retour depuis l'appli Meta AI après l'enregistrement ou une autorisation.
        .onOpenURL { url in
          Task { await glasses.handleURL(url) }
        }
    }
  }
}

/// Action « Parler à Claude » dans l'appli Raccourcis : à mettre sur le bouton Action
/// ou sur « Toucher le dos » (Réglages > Accessibilité > Toucher).
struct AskClaudeIntent: AppIntent {
  static let title: LocalizedStringResource = "Parler à Claude"
  static let description = IntentDescription("Pose une question à Claude dans tes lunettes.")
  static let openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    LaunchTrigger.shared.fire(.talk)
    return .result()
  }
}

/// Prend une photo avec les lunettes et lit le texte visible.
struct ReadWhatISeeIntent: AppIntent {
  static let title: LocalizedStringResource = "Lis-moi ce que je vois"
  static let description = IntentDescription("Les lunettes prennent une photo et l'assistant te lit le texte visible.")
  static let openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    LaunchTrigger.shared.fire(.quick(.lecteur))
    return .result()
  }
}

/// Prend une photo avec les lunettes et décrit la scène.
struct DescribeWhatISeeIntent: AppIntent {
  static let title: LocalizedStringResource = "Décris ce que je vois"
  static let description = IntentDescription("Les lunettes prennent une photo et l'assistant te décrit la scène.")
  static let openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    LaunchTrigger.shared.fire(.quick(.descripteur))
    return .result()
  }
}

/// Rend ces actions disponibles tout de suite dans Siri, Spotlight et Raccourcis.
struct ClaudeShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: AskClaudeIntent(),
      phrases: ["Parler à \(.applicationName)", "Demander à \(.applicationName)"],
      shortTitle: "Parler à Claude",
      systemImageName: "mic.fill"
    )
    AppShortcut(
      intent: ReadWhatISeeIntent(),
      phrases: ["Lis-moi ce que je vois avec \(.applicationName)", "Lire avec \(.applicationName)"],
      shortTitle: "Lis-moi ce que je vois",
      systemImageName: "text.viewfinder"
    )
    AppShortcut(
      intent: DescribeWhatISeeIntent(),
      phrases: ["Décris ce que je vois avec \(.applicationName)", "Décrire avec \(.applicationName)"],
      shortTitle: "Décris ce que je vois",
      systemImageName: "eye"
    )
  }
}
