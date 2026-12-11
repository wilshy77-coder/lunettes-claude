import Foundation

/// Modèles proposés dans les réglages.
enum ClaudeModel: String, CaseIterable, Identifiable {
  case sonnet = "claude-sonnet-5-5"
  case haiku = "claude-haiku-5-5"
  case opus = "claude-opus-5-5"

  var id: String { rawValue }

  var label: String {
    switch self {
    case .sonnet: return "Sonnet 5.5 (recommandé)"
    case .haiku: return "Haiku 5.5 (le plus rapide)"
    case .opus: return "Opus 5.5 (le plus fort)"
    }
  }

  var shortName: String {
    switch self {
    case .sonnet: return "Sonnet"
    case .haiku: return "Haiku"
    case .opus: return "Opus"
    }
  }
}

struct ClaudeError: LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

/// Un tour de conversation, gardé pour les questions de suivi.
struct ChatTurn {
  enum Role: String { case user, assistant }
  let role: Role
  let text: String
  var imageJPEG: Data?
}

/// Appel direct à l'API Claude (Messages), en streaming.
struct ClaudeClient {
  let apiKey: String
  let model: ClaudeModel
  let webSearch: Bool

  private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

  /// Envoie la conversation et appelle `onText` à chaque morceau de réponse.
  /// Rend la réponse complète.
  func streamReply(system: String, turns: [ChatTurn], onText: @escaping @MainActor (String) -> Void) async throws -> String {
    var request = URLRequest(url: Self.endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 60
    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
    request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
    request.setValue("application/json", forHTTPHeaderField: "content-type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body(system: system, turns: turns))

    let (bytes, response) = try await URLSession.shared.bytes(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw ClaudeError(message: "Pas de réponse du serveur.")
    }

    if http.statusCode != 200 {
      var raw = ""
      for try await line in bytes.lines {
        raw += line
        if raw.count > 4000 { break }
      }
      throw ClaudeError(message: Self.describe(status: http.statusCode, body: raw))
    }

    var full = ""
    for try await line in bytes.lines {
      guard line.hasPrefix("data:") else { continue }
      let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
      guard
        let data = payload.data(using: .utf8),
        let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let type = event["type"] as? String
      else { continue }

      switch type {
      case "content_block_delta":
        if let delta = event["delta"] as? [String: Any],
          delta["type"] as? String == "text_delta",
          let text = delta["text"] as? String
        {
          full += text
          await onText(text)
        }
      case "error":
        let message = (event["error"] as? [String: Any])?["message"] as? String
        throw ClaudeError(message: message ?? "Erreur pendant la réponse.")
      case "message_stop":
        return full
      default:
        continue
      }
    }
    return full
  }

  private func body(system: String, turns: [ChatTurn]) -> [String: Any] {
    let messages: [[String: Any]] = turns.map { turn in
      var content: [[String: Any]] = []
      if let jpeg = turn.imageJPEG {
        content.append([
          "type": "image",
          "source": [
            "type": "base64",
            "media_type": "image/jpeg",
            "data": jpeg.base64EncodedString(),
          ],
        ])
      }
      content.append(["type": "text", "text": turn.text])
      return ["role": turn.role.rawValue, "content": content]
    }

    var body: [String: Any] = [
      "model": model.rawValue,
      "max_tokens": 2000,
      "stream": true,
      "system": system,
      "messages": messages,
      // Réponse rapide : peu de réflexion, c'est une conversation à l'oral.
      "output_config": ["effort": "low"],
    ]

    if webSearch {
      body["tools"] = [[
        "type": "web_search_20250305",
        "name": "web_search",
        "max_uses": 3,
        "user_location": [
          "type": "approximate",
          "country": "FR",
          "timezone": "Europe/Paris",
        ],
      ]]
    }
    return body
  }

  private static func describe(status: Int, body: String) -> String {
    var apiMessage: String?
    if let data = body.data(using: .utf8),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let error = json["error"] as? [String: Any]
    {
      apiMessage = error["message"] as? String
    }
    switch status {
    case 401: return "Clé API refusée. Vérifie-la dans les réglages."
    case 402, 403: return "Accès refusé. Vérifie ton crédit sur console.anthropic.com."
    case 429: return "Trop de demandes d'un coup. Réessaie dans un instant."
    case 529, 503: return "Les serveurs de Claude sont surchargés. Réessaie dans un instant."
    default: return apiMessage ?? "Erreur \(status) de l'API Claude."
    }
  }
}
