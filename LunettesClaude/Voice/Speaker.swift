import AVFoundation
import Foundation

/// Lit les réponses à voix haute dans les lunettes, phrase par phrase
/// (on commence à parler avant que Claude ait fini d'écrire).
@MainActor
final class Speaker: NSObject {
  private let synthesizer = AVSpeechSynthesizer()
  private var pending = 0
  private var idleWaiters: [Waiter<Bool>] = []
  private var buffer = ""

  /// Vitesse de lecture (0.5 = normal pour iOS).
  var rate: Float = AVSpeechUtteranceDefaultSpeechRate

  /// Voix choisie dans les réglages (vide = la meilleure voix française installée).
  var voiceIdentifier = "" {
    didSet {
      if voiceIdentifier != oldValue { cachedVoice = nil }
    }
  }

  override init() {
    super.init()
    synthesizer.delegate = self
    // On gère nous-mêmes la session audio (route vers les lunettes).
    synthesizer.usesApplicationAudioSession = true
  }

  var isSpeaking: Bool { pending > 0 }

  private var cachedVoice: AVSpeechSynthesisVoice?

  private var voice: AVSpeechSynthesisVoice? {
    if let cachedVoice { return cachedVoice }
    let chosen = voiceIdentifier.isEmpty ? nil : AVSpeechSynthesisVoice(identifier: voiceIdentifier)
    let resolved = chosen ?? Self.bestFrenchVoice()
    cachedVoice = resolved
    return resolved
  }

  /// La meilleure voix française installée sur le téléphone.
  nonisolated static func bestFrenchVoice() -> AVSpeechSynthesisVoice? {
    let french = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "fr-FR" }
    return french.max { $0.quality.rawValue < $1.quality.rawValue }
      ?? AVSpeechSynthesisVoice(language: "fr-FR")
  }

  struct VoiceOption: Identifiable, Hashable {
    let id: String
    let name: String
  }

  /// Les voix françaises installées, les meilleures d'abord.
  nonisolated static func frenchVoices() -> [VoiceOption] {
    AVSpeechSynthesisVoice.speechVoices()
      .filter { $0.language.hasPrefix("fr") }
      .sorted { $0.quality.rawValue > $1.quality.rawValue }
      .map { voice in
        let quality: String
        switch voice.quality {
        case .premium: quality = "premium"
        case .enhanced: quality = "améliorée"
        default: quality = "standard"
        }
        let region = voice.language == "fr-FR" ? "" : " (\(voice.language))"
        return VoiceOption(id: voice.identifier, name: "\(voice.name)\(region) · \(quality)")
      }
  }

  /// Dit une phrase complète tout de suite (après celles déjà en file).
  func say(_ text: String) {
    let spoken = Self.cleanForSpeech(text)
    guard !spoken.isEmpty else { return }
    let utterance = AVSpeechUtterance(string: spoken)
    utterance.voice = voice
    utterance.rate = rate
    utterance.postUtteranceDelay = 0.05
    pending += 1
    synthesizer.speak(utterance)
  }

  /// Ajoute un morceau de texte qui arrive en direct ; lit chaque phrase dès qu'elle est complète.
  func feed(_ chunk: String) {
    buffer += chunk
    while let cut = Self.sentenceEnd(in: buffer) {
      let sentence = String(buffer[..<cut])
      buffer = String(buffer[cut...])
      say(sentence)
    }
  }

  /// Lit ce qui reste dans le tampon (fin de réponse).
  func flush() {
    let rest = buffer
    buffer = ""
    say(rest)
  }

  /// Attend que tout soit lu (avec un délai max, au cas où la voix ne sortirait jamais).
  func waitUntilDone(timeout: TimeInterval = 120) async {
    guard pending > 0 else { return }
    let waiter = Waiter<Bool>()
    idleWaiters.append(waiter)
    if await waiter.wait(timeout: timeout) == nil {
      // Rien n'est revenu à temps : on remet le compteur à zéro pour ne pas bloquer la suite.
      synthesizer.stopSpeaking(at: .immediate)
      pending = 0
      notifyIdle()
    }
  }

  func stop() {
    buffer = ""
    synthesizer.stopSpeaking(at: .immediate)
    pending = 0
    notifyIdle()
  }

  private func utteranceEnded() {
    pending = max(0, pending - 1)
    if pending == 0 { notifyIdle() }
  }

  private func notifyIdle() {
    let waiters = idleWaiters
    idleWaiters = []
    waiters.forEach { $0.fulfill(true) }
  }

  // MARK: - Découpage du texte

  /// Position juste après la première fin de phrase « assez longue » du tampon.
  nonisolated static func sentenceEnd(in text: String) -> String.Index? {
    var index = text.startIndex
    var count = 0
    while index < text.endIndex {
      let char = text[index]
      count += 1
      let next = text.index(after: index)
      if char == "\n" && count > 1 {
        return next
      }
      if ".!?…:;".contains(char), count >= 25 {
        // Il faut un espace (ou un saut de ligne) après, sinon c'est peut-être « 3.5 » ou « etc.).
        if next < text.endIndex, text[next] == " " || text[next] == "\n" {
          return next
        }
      }
      index = next
    }
    return nil
  }

  /// Retire ce qui ne se lit pas bien (markdown, émojis, liens).
  nonisolated static func cleanForSpeech(_ text: String) -> String {
    var result = text
    for token in ["**", "__", "`", "#", "*", "•", "|"] {
      result = result.replacingOccurrences(of: token, with: "")
    }
    result = result.replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
    result = result.replacingOccurrences(of: #"^\s*[-–]\s+"#, with: "", options: .regularExpression)
    result = String(result.unicodeScalars.filter { !$0.properties.isEmojiPresentation })
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

extension Speaker: AVSpeechSynthesizerDelegate {
  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    Task { @MainActor in self.utteranceEnded() }
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    Task { @MainActor in self.utteranceEnded() }
  }
}
