import AVFoundation
import Foundation
import Speech

/// Bascule l'audio du téléphone sur les lunettes en mode « kit mains libres » (HFP) :
/// micro des lunettes pour t'écouter + haut-parleurs des lunettes pour te répondre.
enum AudioRoute {
  /// `.allowBluetooth` (HFP). Valeur brute pour compiler avec tous les SDK iOS
  /// (l'option a été renommée `.allowBluetoothHFP` dans iOS 26).
  private static let allowBluetoothHFP = AVAudioSession.CategoryOptions(rawValue: 0x4)

  static func requestPermissions() async -> (micro: Bool, speech: Bool) {
    let micro = await AVAudioApplication.requestRecordPermission()
    let speech = await SpeechListener.requestAuthorization()
    return (micro, speech)
  }

  /// Déjà autorisé (sans rien demander) ?
  static var hasPermissions: Bool {
    AVAudioApplication.shared.recordPermission == .granted
      && SFSpeechRecognizer.authorizationStatus() == .authorized
  }

  /// Rend `true` si le micro des lunettes est bien actif.
  @discardableResult
  static func activateGlassesHeadset() async -> Bool {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playAndRecord, mode: .default, options: [allowBluetoothHFP, .defaultToSpeaker])
      try session.setActive(true, options: .notifyOthersOnDeactivation)
    } catch {
      NSLog("[LunettesClaude] Session audio : \(error.localizedDescription)")
      return false
    }

    if let glassesMic = session.availableInputs?.first(where: { $0.portType == .bluetoothHFP }) {
      try? session.setPreferredInput(glassesMic)
    }

    // La route Bluetooth met un peu de temps à se stabiliser (doc Meta : ~2 s max).
    for _ in 0..<20 {
      if isGlassesMicActive { return true }
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return isGlassesMicActive
  }

  static var isGlassesMicActive: Bool {
    AVAudioSession.sharedInstance().currentRoute.inputs.contains { $0.portType == .bluetoothHFP }
  }

  static func deactivate() {
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }
}
