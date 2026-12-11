import Foundation
import Observation
import UIKit

/// Une bulle de la conversation affichée à l'écran.
struct ChatBubble: Identifiable {
  enum Role { case user, assistant }
  let id = UUID()
  let role: Role
  var text: String
  var image: UIImage?
  var isError = false
}

/// Le chef d'orchestre : écoute ta question, regarde par la caméra des lunettes,
/// demande à l'IA (Claude ou Apple Intelligence) et te lit la réponse.
@Observable
@MainActor
final class Assistant {
  enum Phase: Equatable {
    case idle, starting, listening, looking, thinking, speaking

    var label: String {
      switch self {
      case .idle: return "Touche pour parler"
      case .starting: return "Connexion…"
      case .listening: return "Je t'écoute…"
      case .looking: return "Je regarde…"
      case .thinking: return "Je réfléchis…"
      case .speaking: return "Je réponds…"
      }
    }
  }

  // MARK: - État affiché

  var phase: Phase = .idle
  /// Ce que la reconnaissance vocale entend en direct.
  var heard = ""
  var bubbles: [ChatBubble] = []
  var errorMessage: String?
  var hasAPIKey = Keychain.loadAPIKey() != nil
  var micAndSpeechAllowed = AudioRoute.hasPermissions
  var appleStatus = AppleAI.status
  /// Une session est en cours (bouton en mode « Stop »).
  private(set) var isActive = false

  // MARK: - Réglages (sauvegardés)

  var provider: AIProvider
  var model: ClaudeModel
  var persona: Persona
  var webSearch: Bool
  var useCamera: Bool
  var conversationMode: Bool
  var speechRate: Double
  var voiceID: String

  @ObservationIgnored let history = HistoryStore()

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
    let hasKey = Keychain.loadAPIKey() != nil
    let defaultProvider: AIProvider = hasKey ? .claude : (AppleAI.status.isReady ? .apple : .claude)
    provider = AIProvider(rawValue: defaults.string(forKey: "provider") ?? "") ?? defaultProvider
    model = ClaudeModel(rawValue: defaults.string(forKey: "model") ?? "") ?? .sonnet
    persona = Persona(rawValue: defaults.string(forKey: "persona") ?? "") ?? .assistant
    webSearch = defaults.object(forKey: "webSearch") as? Bool ?? true
    useCamera = defaults.object(forKey: "useCamera") as? Bool ?? true
    conversationMode = defaults.object(forKey: "conversationMode") as? Bool ?? true
    speechRate = defaults.object(forKey: "speechRate") as? Double ?? Double(0.52)
    voiceID = defaults.string(forKey: "voiceID") ?? ""

    listener.onPartial = { [weak self] text in self?.heard = text }
    glasses.onVoiceLaunch = { [weak self] in self?.activate() }
    LaunchTrigger.shared.setHandler { [weak self] action in self?.handleLaunch(action) }
  }

  func saveSettings() {
    let defaults = UserDefaults.standard
    defaults.set(provider.rawValue, forKey: "provider")
    defaults.set(model.rawValue, forKey: "model")
    defaults.set(persona.rawValue, forKey: "persona")
    defaults.set(webSearch, forKey: "webSearch")
    defaults.set(useCamera, forKey: "useCamera")
    defaults.set(conversationMode, forKey: "conversationMode")
    defaults.set(speechRate, forKey: "speechRate")
    defaults.set(voiceID, forKey: "voiceID")
  }

  func setAPIKey(_ key: String) {
    Keychain.saveAPIKey(key)
    hasAPIKey = Keychain.loadAPIKey() != nil
    if hasAPIKey { provider = .claude }
    saveSettings()
  }

  func refreshAppleStatus() {
    appleStatus = AppleAI.status
  }

  func requestMicAndSpeech() async {
    let result = await AudioRoute.requestPermissions()
    micAndSpeechAllowed = result.micro && result.speech
    if !micAndSpeechAllowed {
      errorMessage = "Autorise le micro et la reconnaissance vocale dans Réglages › Claude Lunettes."
    }
  }

  // MARK: - Moteur utilisé

  /// Le moteur qui répondra vraiment : si Claude n'a pas de clé, on passe sur Apple Intelligence (gratuit).
  var effectiveProvider: AIProvider? {
    switch provider {
    case .claude:
      if hasAPIKey { return .claude }
      return appleStatus.isReady ? .apple : nil
    case .apple:
      return appleStatus.isReady ? .apple : nil
    }
  }

  var engineLabel: String {
    switch effectiveProvider {
    case .claude: return "Claude \(model.shortName)"
    case .apple: return "Apple Intelligence"
    case nil: return "Aucune IA prête"
    }
  }

  private var missingEngineMessage: String {
    if provider == .apple { return appleStatus.explanation }
    return "Ajoute ta clé API Claude dans les réglages, ou choisis Apple Intelligence (gratuit)."
  }

  // MARK: - Commandes

  func toggle() {
    if isActive { cancel() } else { activate() }
  }

  /// Écoute une question à la voix.
  func activate() {
    start { await $0.runSession($1, typed: nil, forceCamera: false) }
  }

  /// Pose une question écrite (ou une suggestion), sans passer par le micro.
  func ask(_ text: String, forceCamera: Bool = false) {
    let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !question.isEmpty else { return }
    start { await $0.runSession($1, typed: question, forceCamera: forceCamera) }
  }

  /// Action rapide du mode choisi : photo + question toute prête.
  func quickAction() {
    ask(persona.quickQuestion, forceCamera: true)
  }

  /// Relit un texte dans les lunettes.
  func speak(_ text: String) {
    start { assistant, session in
      assistant.phase = .speaking
      assistant.applyVoiceSettings()
      await AudioRoute.activateGlassesHeadset()
      assistant.speaker.feed(text)
      assistant.speaker.flush()
      await assistant.speaker.waitUntilDone()
      assistant.finish(session)
    }
  }

  func previewVoice() {
    speak("Salut ! Voilà ma voix. Tu peux régler la vitesse comme tu veux.")
  }

  func cancel() {
    runTask?.cancel()
    generation += 1
    listener.stop()
    speaker.stop()
    bubbles.removeAll { $0.role == .assistant && $0.text.isEmpty }
    cleanUp()
  }

  /// Efface la conversation en cours (l'historique, lui, reste).
  func newConversation() {
    guard !isActive else { return }
    turns = []
    bubbles = []
    heard = ""
    errorMessage = nil
    lastExchange = .distantPast
  }

  private func start(_ work: @escaping @MainActor (Assistant, Int) async -> Void) {
    guard runTask == nil else { return }
    generation += 1
    let current = generation
    isActive = true
    phase = .starting
    runTask = Task { [weak self] in
      guard let self else { return }
      await work(self, current)
    }
  }

  private func handleLaunch(_ action: LaunchAction) {
    switch action {
    case .talk:
      activate()
    case .quick(let newPersona):
      persona = newPersona
      saveSettings()
      quickAction()
    }
  }

  private func applyVoiceSettings() {
    speaker.rate = Float(speechRate)
    speaker.voiceIdentifier = voiceID
  }

  // MARK: - Une session (une ou plusieurs questions d'affilée)

  private func runSession(_ session: Int, typed: String?, forceCamera: Bool) async {
    errorMessage = nil
    refreshAppleStatus()
    applyVoiceSettings()

    if typed == nil, !micAndSpeechAllowed {
      await requestMicAndSpeech()
      guard micAndSpeechAllowed else { return finish(session) }
    }

    // Le micro des lunettes doit être prêt AVANT d'allumer la caméra (consigne Meta).
    await AudioRoute.activateGlassesHeadset()

    guard let engine = effectiveProvider else {
      errorMessage = missingEngineMessage
      speaker.say(provider == .apple ? "Apple Intelligence n'est pas prêt sur ce téléphone." : "Il me faut ta clé API Claude, ou choisis Apple Intelligence dans les réglages.")
      await speaker.waitUntilDone(timeout: 10)
      return finish(session)
    }

    // Au-delà de 5 minutes sans parler, on repart sur une conversation neuve.
    if Date().timeIntervalSince(lastExchange) > 300 {
      turns = []
      bubbles = []
    }

    if typed == nil {
      speaker.say("Oui ?")
      await speaker.waitUntilDone(timeout: 4)
    }

    var pendingTyped = typed
    var firstQuestion = true
    while !Task.isCancelled {
      let wantsCamera = useCamera || forceCamera
      // On allume la caméra pendant que tu parles pour gagner du temps.
      let glasses = self.glasses
      let cameraTask: Task<Void, Never>? = wantsCamera ? Task { await glasses.prepareCamera() } : nil

      let question: String?
      if let text = pendingTyped {
        question = text
        pendingTyped = nil
      } else {
        phase = .listening
        heard = ""
        question = await listener.listen(initialTimeout: firstQuestion ? 7 : 6)
      }
      if Task.isCancelled { break }

      guard let question else {
        await cameraTask?.value
        glasses.stopCamera()
        heard = ""
        if firstQuestion {
          speaker.say("Je t'ai pas entendu.")
          await speaker.waitUntilDone(timeout: 5)
        }
        break
      }

      if typed == nil, Self.isGoodbye(question) {
        await cameraTask?.value
        glasses.stopCamera()
        heard = ""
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

      if forceCamera, image == nil {
        heard = ""
        errorMessage = "Pas d'image : vérifie que les lunettes sont connectées et que la caméra est autorisée."
        speaker.say("Je ne vois rien, la caméra des lunettes n'est pas disponible.")
        await speaker.waitUntilDone(timeout: 6)
        break
      }

      await answer(question, image: image, engine: engine)
      firstQuestion = false
      if typed != nil || !conversationMode { break }
    }

    finish(session)
  }

  /// Envoie une question à l'IA, affiche et lit la réponse.
  private func answer(_ question: String, image: Data?, engine: AIProvider) async {
    phase = .thinking
    heard = ""
    bubbles.append(ChatBubble(role: .user, text: question, image: image.flatMap { UIImage(data: $0) }))
    let reply = ChatBubble(role: .assistant, text: "")
    let replyID = reply.id
    bubbles.append(reply)

    turns = Self.trimmedHistory(turns)
    turns.append(ChatTurn(role: .user, text: question, imageJPEG: image))

    do {
      let full: String
      switch engine {
      case .claude:
        guard let apiKey = Keychain.loadAPIKey(), !apiKey.isEmpty else {
          throw ClaudeError(message: "Clé API introuvable.")
        }
        let client = ClaudeClient(apiKey: apiKey, model: model, webSearch: webSearch)
        full = try await client.streamReply(system: systemPrompt(engine: .claude, hasImage: image != nil), turns: turns) { [weak self] chunk in
          guard let self else { return }
          self.appendToBubble(replyID, chunk)
          self.phase = .speaking
          self.speaker.feed(chunk)
        }
        speaker.flush()

      case .apple:
        var seen: String?
        if let image {
          seen = await ImageInsight.describe(image)
        }
        if Task.isCancelled { return }
        let text = try await AppleAI.reply(
          instructions: systemPrompt(engine: .apple, hasImage: image != nil),
          prompt: applePrompt(question: question, seen: seen)
        )
        if Task.isCancelled { return }
        appendToBubble(replyID, text)
        phase = .speaking
        speaker.feed(text)
        speaker.flush()
        full = text
      }

      turns.append(ChatTurn(role: .assistant, text: full.isEmpty ? "…" : full))
      lastExchange = Date()
      history.add(
        HistoryEntry(
          date: Date(),
          question: question,
          answer: full,
          persona: persona.rawValue,
          engine: engine == .claude ? "Claude \(model.shortName)" : "Apple Intelligence",
          thumbnail: image.flatMap { UIImage(data: $0)?.jpegForClaude(maxSide: 360, quality: 0.6) }
        ))
    } catch {
      if !turns.isEmpty { turns.removeLast() }
      if Task.isCancelled { return }
      errorMessage = error.localizedDescription
      if let index = bubbles.firstIndex(where: { $0.id == replyID }) {
        bubbles[index].text = error.localizedDescription
        bubbles[index].isError = true
      }
      speaker.say("Oups, ça a planté. \(error.localizedDescription)")
    }

    phase = .speaking
    await speaker.waitUntilDone()
  }

  private func appendToBubble(_ id: UUID, _ text: String) {
    guard let index = bubbles.firstIndex(where: { $0.id == id }) else { return }
    bubbles[index].text += text
  }

  /// Fin normale d'une session (ignorée si elle a été annulée entre-temps).
  private func finish(_ session: Int) {
    guard session == generation else { return }
    cleanUp()
  }

  private func cleanUp() {
    glasses.stopCamera()
    phase = .idle
    heard = ""
    isActive = false
    runTask = nil
    AudioRoute.deactivate()
  }

  // MARK: - Consignes pour l'IA

  private func systemPrompt(engine: AIProvider, hasImage: Bool) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "fr_FR")
    formatter.dateFormat = "EEEE d MMMM yyyy 'à' HH'h'mm"
    let now = formatter.string(from: Date())

    let identity =
      engine == .claude
      ? "Tu es Claude, un assistant IA créé par Anthropic."
      : "Tu es l'assistant vocal de l'appli Claude Lunettes, propulsé par Apple Intelligence directement sur l'iPhone."

    var prompt = """
      \(identity) On te parle à travers des lunettes connectées Ray-Ban Meta : \
      la personne t'entend dans ses oreilles et n'a aucun écran sous les yeux.

      Règles pour tes réponses :
      - Réponds en français, à l'oral, naturellement et sur un ton décontracté (tutoiement).
      - Fais court : une à trois phrases en général. Développe seulement si on te le demande.
      - Pas de markdown, pas de listes, pas d'émojis, pas de liens : tout est lu à voix haute. \
      Écris les nombres, unités et abréviations comme on les prononce.
      - La question vient souvent d'une reconnaissance vocale qui peut se tromper : devine le sens le plus probable.
      - Nous sommes le \(now) (heure de Paris).
      """

    if hasImage {
      if engine == .claude {
        prompt += """

          - L'image jointe montre ce que la personne voit à travers ses lunettes au moment où elle parle. \
          Sers-t'en quand la question s'y rapporte (« c'est quoi ça », « lis-moi ça », « ça vaut combien »), sinon ignore-la. \
          Si elle est floue, sombre ou mal cadrée, dis-le simplement et propose de regarder à nouveau.
          """
      } else {
        prompt += """

          - Le message contient une analyse automatique de ce que voit la caméra des lunettes (texte lu et objets reconnus, \
          ces derniers en anglais). Sers-t'en si la question s'y rapporte. Tu ne vois pas l'image toi-même : \
          n'invente pas de détails qui ne sont pas dans cette analyse.
          """
      }
    }

    if engine == .claude, webSearch {
      prompt += """

        - Tu peux chercher sur le web pour l'actualité, les horaires, les prix, la météo ou tout ce qui change. \
        Ne cite pas tes sources à voix haute sauf si on te le demande.
        """
    } else if engine == .apple {
      prompt += """

        - Tu n'as pas accès à internet : pour l'actualité, la météo ou les prix du moment, dis-le simplement.
        """
    }

    if !persona.instructions.isEmpty {
      prompt += "\n" + persona.instructions
    }
    return prompt
  }

  /// Apple Intelligence repart de zéro à chaque question : on lui redonne la fin de la conversation.
  private func applePrompt(question: String, seen: String?) -> String {
    var parts: [String] = []
    let previous = turns.dropLast().suffix(4)
    if !previous.isEmpty {
      let lines = previous.map { turn in
        (turn.role == .user ? "Moi : " : "Toi : ") + String(turn.text.prefix(400))
      }
      parts.append("Début de notre conversation :\n" + lines.joined(separator: "\n"))
    }
    if let seen, !seen.isEmpty {
      parts.append("Ce que voit la caméra des lunettes en ce moment (analyse automatique) :\n" + seen)
    }
    parts.append("Ma question : " + question)
    return parts.joined(separator: "\n\n")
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

/// Ce qu'un raccourci iOS (Siri, bouton Action, Toucher le dos) demande de faire.
enum LaunchAction {
  case talk
  case quick(Persona)
}

/// Permet de déclencher l'assistant depuis un raccourci iOS.
@MainActor
final class LaunchTrigger {
  static let shared = LaunchTrigger()
  private var handler: ((LaunchAction) -> Void)?
  private var pending: LaunchAction?

  func fire(_ action: LaunchAction = .talk) {
    if let handler {
      handler(action)
    } else {
      pending = action
    }
  }

  func setHandler(_ newHandler: @escaping (LaunchAction) -> Void) {
    handler = newHandler
    if let pending {
      self.pending = nil
      newHandler(pending)
    }
  }
}
