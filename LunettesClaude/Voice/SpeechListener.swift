import AVFoundation
import Foundation
import Speech

/// Écoute une question (micro des lunettes) et la transcrit en texte, en français.
/// S'arrête tout seul quand tu as fini de parler.
@MainActor
final class SpeechListener {
  /// Texte en cours de reconnaissance (pour l'afficher en direct).
  var onPartial: ((String) -> Void)?

  private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR"))
  private var engine: AVAudioEngine?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var finishWaiter: Waiter<String>?

  private var text = ""
  private var lastChange = Date()
  private var isFinal = false

  nonisolated static func requestAuthorization() async -> Bool {
    await withCheckedContinuation { continuation in
      SFSpeechRecognizer.requestAuthorization { status in
        continuation.resume(returning: status == .authorized)
      }
    }
  }

  var isAvailable: Bool { recognizer?.isAvailable ?? false }

  /// Écoute jusqu'à ce que tu te taises.
  /// - Parameters:
  ///   - silence: blanc (en s) qui marque la fin de ta phrase.
  ///   - initialTimeout: si rien n'est dit pendant ce temps, on abandonne.
  ///   - maxDuration: durée max d'une question.
  /// - Returns: la phrase reconnue, ou `nil` si rien d'exploitable.
  func listen(silence: TimeInterval = 1.4, initialTimeout: TimeInterval = 7, maxDuration: TimeInterval = 25) async -> String? {
    stop()
    guard let recognizer, recognizer.isAvailable else { return nil }

    text = ""
    isFinal = false
    lastChange = Date()
    let started = Date()

    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = true
    request.addsPunctuation = true
    self.request = request

    // Moteur neuf à chaque question : le format du micro change selon la route Bluetooth.
    let engine = AVAudioEngine()
    self.engine = engine
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      stop()
      return nil
    }
    input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTap(for: request))

    engine.prepare()
    do {
      try engine.start()
    } catch {
      NSLog("[LunettesClaude] Micro : \(error.localizedDescription)")
      stop()
      return nil
    }

    task = recognizer.recognitionTask(
      with: request,
      resultHandler: Self.makeResultHandler { [weak self] newText, done in
        Task { @MainActor in self?.update(text: newText, done: done) }
      }
    )

    let waiter = Waiter<String>()
    finishWaiter = waiter

    // Surveille les blancs pour savoir quand tu as fini.
    Task { @MainActor [weak self] in
      while let self, self.finishWaiter === waiter {
        let now = Date()
        let hasText = !self.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if self.isFinal
          || (hasText && now.timeIntervalSince(self.lastChange) >= silence)
          || (!hasText && now.timeIntervalSince(started) >= initialTimeout)
          || now.timeIntervalSince(started) >= maxDuration
        {
          waiter.fulfill(self.text)
          break
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
      }
    }

    let heard = await waiter.wait(timeout: maxDuration + 2) ?? text
    stop()
    let cleaned = heard.trimmingCharacters(in: .whitespacesAndNewlines)
    return cleaned.isEmpty ? nil : cleaned
  }

  func stop() {
    finishWaiter?.cancel()
    finishWaiter = nil
    if let engine {
      if engine.isRunning { engine.stop() }
      engine.inputNode.removeTap(onBus: 0)
    }
    engine = nil
    request?.endAudio()
    request = nil
    task?.cancel()
    task = nil
  }

  private func update(text newText: String?, done: Bool) {
    if let newText, newText != text {
      text = newText
      lastChange = Date()
      onPartial?(newText)
    }
    if done { isFinal = true }
  }

  // Ces fermetures tournent sur des threads audio : on les fabrique hors du MainActor.
  nonisolated private static func makeTap(for request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
    return { buffer, _ in
      request.append(buffer)
    }
  }

  nonisolated private static func makeResultHandler(
    _ forward: @escaping @Sendable (String?, Bool) -> Void
  ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
    return { result, error in
      let newText = result?.bestTranscription.formattedString
      let done = (result?.isFinal ?? false) || error != nil
      forward(newText, done)
    }
  }
}
