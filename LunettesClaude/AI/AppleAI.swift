import Foundation

#if canImport(FoundationModels)
  import FoundationModels
#endif

/// Le moteur qui répond : le vrai Claude (clé API) ou Apple Intelligence (gratuit, sur l'iPhone).
enum AIProvider: String, CaseIterable, Identifiable {
  case claude
  case apple

  var id: String { rawValue }

  var label: String {
    switch self {
    case .claude: return "Claude"
    case .apple: return "Apple (gratuit)"
    }
  }

  var icon: String {
    switch self {
    case .claude: return "sparkle"
    case .apple: return "apple.logo"
    }
  }

  var footer: String {
    switch self {
    case .claude:
      return "Le vrai Claude d'Anthropic : le plus intelligent, il voit vraiment l'image et peut chercher sur le web. "
        + "Il faut une clé API (moins d'un centime par question). Un abonnement claude.ai (Pro ou Max) ne donne pas accès à l'API."
    case .apple:
      return "Apple Intelligence tourne directement sur ton iPhone : gratuit, sans clé et même sans internet. "
        + "Il est moins fort que Claude et ne cherche pas sur le web. Il ne voit pas l'image lui-même : l'appli lui décrit "
        + "le texte et les objets repérés par la caméra. Il faut un iPhone 15 Pro ou plus récent, iOS 26 et Apple Intelligence activé."
    }
  }
}

/// Accès au modèle d'Apple Intelligence qui tourne sur l'iPhone (iOS 26 et plus).
enum AppleAI {
  enum Status: Equatable {
    case ready, needsNewerIOS, deviceNotEligible, notEnabled, downloading, unavailable

    var isReady: Bool { self == .ready }

    var explanation: String {
      switch self {
      case .ready: return "Apple Intelligence est prêt sur ton iPhone."
      case .needsNewerIOS: return "Il faut iOS 26 ou plus pour Apple Intelligence."
      case .deviceNotEligible: return "Ton iPhone n'est pas compatible avec Apple Intelligence (il faut un iPhone 15 Pro ou plus récent)."
      case .notEnabled: return "Active Apple Intelligence dans Réglages › Apple Intelligence et Siri."
      case .downloading: return "Le modèle d'Apple Intelligence se télécharge encore. Laisse l'iPhone en charge sur le Wi-Fi."
      case .unavailable: return "Apple Intelligence n'est pas disponible pour le moment."
      }
    }
  }

  static var status: Status {
    #if canImport(FoundationModels)
      if #available(iOS 26.0, *) {
        let availability = SystemLanguageModel.default.availability
        if case .available = availability { return .ready }
        if case .unavailable(let reason) = availability {
          switch reason {
          case .deviceNotEligible: return .deviceNotEligible
          case .appleIntelligenceNotEnabled: return .notEnabled
          case .modelNotReady: return .downloading
          @unknown default: return .unavailable
          }
        }
        return .unavailable
      }
    #endif
    return .needsNewerIOS
  }

  /// Pose une question au modèle de l'iPhone et rend sa réponse complète.
  static func reply(instructions: String, prompt: String) async throws -> String {
    #if canImport(FoundationModels)
      if #available(iOS 26.0, *) {
        let session = LanguageModelSession(instructions: instructions)
        do {
          let response = try await session.respond(to: prompt)
          return response.content
        } catch let error as LanguageModelSession.GenerationError {
          throw ClaudeError(message: describe(error))
        }
      }
    #endif
    throw ClaudeError(message: Status.needsNewerIOS.explanation)
  }

  #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func describe(_ error: LanguageModelSession.GenerationError) -> String {
      switch error {
      case .exceededContextWindowSize:
        return "La conversation est trop longue pour Apple Intelligence. Lance une nouvelle conversation."
      case .guardrailViolation:
        return "Apple Intelligence a refusé de répondre à cette question."
      case .unsupportedLanguageOrLocale:
        return "Apple Intelligence ne gère pas cette langue sur ton iPhone."
      default:
        return error.localizedDescription
      }
    }
  #endif
}
