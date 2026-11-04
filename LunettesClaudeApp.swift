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
    LaunchTrigger.shared.fire()
    return .result()
  }
}
