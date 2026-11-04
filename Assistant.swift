import Foundation
import Observation
import UIKit

/// Le chef d'orchestre : écoute ta question, regarde par la caméra des lunettes,
/// demande à Claude et te lit la réponse.
@Observable
@MainActor
final class Assistant {
  enum Phase: Equatable {
    case idle, starting, listening, looking, thinking, speaking

    var label: String {
      switch self {
      case .idle: return "Appuie pour parler"
      case .starting: return "Connexion aux lunettes…"
      case .listening: return "Je t'écoute…"
      case .looking: return "Je regarde…"
      case .thinking: return "Je réfléchis…"
      case .speaking: return "Je réponds…"
      }
    }
  }

  // MARK: - État affiché

  var phase: Phase = .idle
  var heard = ""
  var answer = ""
  var errorMessage: String?
  var hasAPIKey = Keychain.loadAPIKey() != nil
  var micAndSpeechAllowed = AudioRoute.hasPermissions

  // MARK: - Réglages (sauvegardés)

  var model: ClaudeModel
  var webSearch: Bool
  var useCamera: Bool
  var conversationMode: Bool

  // MARK: - Interne

  @ObservationIgnored private let glasses: GlassesManager
  @ObservationIgnored private let listener = SpeechListener()
  @ObservationIgnored private let speaker = Speaker()
  @ObservationIgnored private var turns: [ChatTurn] = []
  @ObservationIgnored private var lastExchange = Date.distantPast
  @ObservationIgnored private var runTask: Task<Void, Never>?
  /// Change à chaque session : une ancienne session annulée ne peut pas couper la nouvelle.
  @ObservationIgnored private var generation = 0

  init(glasses: GlassesManager) {
    self.glasses = glasses
    let defaults = UserDefaults.standard
    model = ClaudeModel(rawValue: defaults.string(forKey: "model") ?? "") ?? .sonnet
    webSearch = defaults.object(forKey: "webSearch") as? Bool ?? true
    useCamera = defaults.object(forKey: "useCamera") as? Bool ?? true
    conversationMode = defaults.object(forKey: "conversationMode") as? Bool ?? true

    listener.onPartial = { [weak self] text in self?.heard = text }
    glasses.onVoiceLaunch = { [weak self] in self?.activate() }
    LaunchTrigger.shared.setHandler { [weak self] in self?.activate() }
  }

  func saveSettings() {
    let defaults = UserDefaults.standard
    defaults.set(model.rawValue, forKey: "model")
    defaults.set(webSearch, forKey: "webSearch")
    defaults.set(useCamera, forKey: "useCamera")
    defaults.set(conversationMode, forKey: "conversationMode")
  }

  func setAPIKey(_ key: String) {
    Keychain.saveAPIKey(key)
    hasAPIKey = Keychain.loadAPIKey() != nil
  }

  func requestMicAndSpeech() async {
    let result = await AudioRoute.requestPermissions()
    micAndSpeechAllowed = result.micro && result.speech
    if !micAndSpeechAllowed {
      errorMessage = "Autorise le micro et la reconnaissance vocale dans Réglages > Claude Lunettes."
    }
  }

  // MARK: - Commandes

  /// Une session est en cours (bouton en mode « Stop »).
  private(set) var isActive = false

  func toggle() {
    if isActive { cancel() } else { activate() }
  }

  func activate() {
    guard runTask == nil else { return }
    generation += 1
    let current = generation
    isActive = true
    phase = .starting
    runTask = Task { [weak self] in
      await self?.runSession(current)
    }
  }

  func cancel() {
    runTask?.cancel()
    generation += 1
    listener.stop()
    speaker.stop()
    cleanUp()
  }

  // MARK: - Une session (une ou plusieurs questions d'affilée)

  private func runSession(_ session: Int) async {
    errorMessage = nil

    if !micAndSpeechAllowed {
      await requestMicAndSpeech()
      guard micAndSpeechAllowed else { return finish(session) }
    }

    // Le micro des lunettes doit être prêt AVANT d'allumer la caméra (consigne Meta).
    await AudioRoute.activateGlassesHeadset()

    guard let apiKey = Keychain.loadAPIKey(), !apiKey.isEmpty else {
      errorMessage = "Ajoute ta clé API Claude dans les réglages (roue crantée)."
      speaker.say("Il me faut ta clé API Claude. Ajoute-la dans les réglages de l'appli.")
      await speaker.waitUntilDone(timeout: 10)
      return finish(session)
    }

    // Au-delà de 5 minutes sans parler, on repart sur une conversation neuve.
    if Date().timeIntervalSince(lastExchange) > 300 {
      turns = []
    }

    speaker.say("Oui ?")
    await speaker.waitUntilDone(timeout: 4)

    var firstQuestion = true
    while !Task.isCancelled {
      // On allume la caméra pendant que tu parles pour gagner du temps.
      let glasses = self.glasses
      let cameraTask: Task<Void, Never>? = useCamera ? Task { await glasses.prepareCamera() } : nil

      phase = .listening
      heard = ""
      let question = await listener.listen(initialTimeout: firstQuestion ? 7 : 6)
      if Task.isCancelled { break }

      guard let question else {
        await cameraTask?.value
        glasses.stopCamera()
        if firstQuestion {
          speaker.say("Je t'ai pas entendu.")
          await speaker.waitUntilDone(timeout: 5)
        }
        break
      }
      heard = question

      if Self.isGoodbye(question) {
        await cameraTask?.value
        glasses.stopCamera()
        speaker.say("Ça marche, à plus !")
        await speaker.waitUntilDone(timeout: 5)
        break
      }

      var image: Data?
      if let cameraTask {
        phase = .looking
        await cameraTask.value
        image = await glasses.grabImage()
        glasses.stopCamera()
      }
      if Task.isCancelled { break }

      phase = .thinking
      answer = ""
      turns = Self.trimmedHistory(turns)
      turns.append(ChatTurn(role: .user, text: question, imageJPEG: image))
      let client = ClaudeClient(apiKey: apiKey, model: model, webSearch: webSearch)

      do {
        let reply = try await client.streamReply(system: systemPrompt(hasImage: image != nil), turns: turns) { [weak self] chunk in
          guard let self else { return }
          self.answer += chunk
          self.phase = .speaking
          self.speaker.feed(chunk)
        }
        speaker.flush()
        turns.append(ChatTurn(role: .assistant, text: reply.isEmpty ? "…" : reply))
        lastExchange = Date()
      } catch {
        if !turns.isEmpty { turns.removeLast() }
        if Task.isCancelled { break }
        errorMessage = error.localizedDescription
        speaker.say("Oups, ça a planté. \(error.localizedDescription)")
      }

      phase = .speaking
      await speaker.waitUntilDone()
      firstQuestion = false
      if !conversationMode { break }
    }

    finish(session)
  }

  /// Fin normale d'une session (ignorée si elle a été annulée entre-temps).
  private func finish(_ session: Int) {
    guard session == generation else { return }
    cleanUp()
  }

  private func cleanUp() {
    glasses.stopCamera()
    phase = .idle
    isActive = false
    runTask = nil
    AudioRoute.deactivate()
  }

  // MARK: - Aides

  private func systemPrompt(hasImage: Bool) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "fr_FR")
    formatter.dateFormat = "EEEE d MMMM yyyy 'à' HH'h'mm"
    let now = formatter.string(from: Date())

    var prompt = """
      Tu es Claude, un assistant IA créé par Anthropic. On te parle à travers des lunettes connectées Ray-Ban Meta : \
      la personne t'entend dans ses oreilles et n'a aucun écran sous les yeux.

      Règles pour tes réponses :
      - Réponds en français, à l'oral, naturellement et sur un ton décontracté (tutoiement).
      - Fais court : une à trois phrases en général. Développe seulement si on te le demande.
      - Pas de markdown, pas de listes, pas d'émojis, pas de liens : tout est lu à voix haute. \
      Écris les nombres, unités et abréviations comme on les prononce.
      - Ta question vient d'une reconnaissance vocale qui peut se tromper : devine le sens le plus probable.
      - Nous sommes le \(now) (heure de Paris).
      """

    if hasImage {
      prompt += """

        - L'image jointe montre ce que la personne voit à travers ses lunettes au moment où elle parle. \
        Sers-t'en quand la question s'y rapporte (« c'est quoi ça », « lis-moi ça », « ça vaut combien »), sinon ignore-la. \
        Si elle est floue, sombre ou mal cadrée, dis-le simplement et propose de regarder à nouveau.
        """
    }
    if webSearch {
      prompt += """

        - Tu peux chercher sur le web pour l'actualité, les horaires, les prix, la météo ou tout ce qui change. \
        Ne cite pas tes sources à voix haute sauf si on te le demande.
        """
    }
    return prompt
  }

  /// Garde les 10 derniers échanges, et seulement la dernière image (moins cher).
  private static func trimmedHistory(_ turns: [ChatTurn]) -> [ChatTurn] {
    var kept = Array(turns.suffix(20))
    if kept.first?.role == .assistant { kept.removeFirst() }
    for index in kept.indices {
      kept[index].imageJPEG = nil
    }
    return kept
  }

  private static func isGoodbye(_ text: String) -> Bool {
    let lowered = text.lowercased()
    guard lowered.count <= 30 else { return false }
    let phrases = ["au revoir", "c'est tout", "c’est tout", "merci c'est bon", "stop", "tais-toi", "laisse tomber", "à plus", "salut claude"]
    return phrases.contains { lowered.contains($0) }
  }
}

/// Permet de déclencher Claude depuis un raccourci iOS (bouton Action, Tap au dos…).
@MainActor
final class LaunchTrigger {
  static let shared = LaunchTrigger()
  private var handler: (() -> Void)?
  private var pending = false

  func fire() {
    if let handler {
      handler()
    } else {
      pending = true
    }
  }

  func setHandler(_ newHandler: @escaping () -> Void) {
    handler = newHandler
    if pending {
      pending = false
      newHandler()
    }
  }
}
