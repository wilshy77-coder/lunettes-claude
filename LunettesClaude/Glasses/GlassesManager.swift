import Foundation
import MWDATCamera
import MWDATCore
import Observation
import UIKit

/// Tout ce qui parle aux lunettes via le kit Meta : enregistrement auprès de
/// l'appli Meta AI, session, caméra, et lancement par « Hey Meta ».
@Observable
@MainActor
final class GlassesManager {
  // MARK: - État visible par l'interface

  var registrationState: RegistrationState
  var devices: [DeviceIdentifier] = []
  var hasActiveDevice = false
  var cameraPermissionGranted = false
  var voiceLaunchListening = false
  var lastError: String?
  /// Dernière image envoyée à Claude (affichée dans l'appli).
  var lastImage: UIImage?

  /// Appelé quand on dit « Hey Meta, lance <nom de l'appli> ».
  @ObservationIgnored var onVoiceLaunch: (() -> Void)?

  var isRegistered: Bool { registrationState == .registered }

  // MARK: - Interne

  @ObservationIgnored private let wearables: any WearablesInterface
  @ObservationIgnored private let selector: AutoDeviceSelector
  @ObservationIgnored private var tasks: [Task<Void, Never>] = []

  @ObservationIgnored private var session: DeviceSession?
  @ObservationIgnored private var sessionState: DeviceSessionState = .idle
  @ObservationIgnored private var sessionStartWaiter: Waiter<Bool>?
  @ObservationIgnored private let sessionTokens = ListenerTokenBag()

  @ObservationIgnored private var camera: MWDATCamera.Camera?
  @ObservationIgnored private let cameraTokens = ListenerTokenBag()
  @ObservationIgnored private let frameStore = FrameStore()
  @ObservationIgnored private var firstFrameWaiter: Waiter<Bool>?
  @ObservationIgnored private var photoWaiter: Waiter<Data>?

  @ObservationIgnored private var voiceStream: VoiceInvocationsStream?
  @ObservationIgnored private var voiceDevice: DeviceIdentifier?
  @ObservationIgnored private let voiceTokens = ListenerTokenBag()

  init() {
    let wearables = Wearables.shared
    self.wearables = wearables
    self.selector = AutoDeviceSelector(wearables: wearables)
    self.registrationState = wearables.registrationState
    self.devices = wearables.devices

    tasks.append(Task { [weak self] in
      for await state in wearables.registrationStateStream() {
        guard let self else { return }
        self.registrationState = state
        if state == .registered {
          await self.refreshCameraPermission()
        }
      }
    })

    tasks.append(Task { [weak self] in
      for await ids in wearables.devicesStream() {
        guard let self else { return }
        self.devices = ids
        self.startVoiceLaunchListening(devices: ids)
      }
    })

    let selector = self.selector
    tasks.append(Task { [weak self] in
      for await id in selector.activeDeviceStream() {
        guard let self else { return }
        self.hasActiveDevice = (id != nil)
      }
    })

    startVoiceLaunchListening(devices: wearables.devices)
    Task { await self.refreshCameraPermission() }
  }

  // MARK: - Enregistrement & autorisations

  /// Ouvre l'appli Meta AI pour autoriser notre appli (à faire une seule fois).
  func connect() async {
    do {
      try await wearables.startRegistration()
    } catch {
      lastError = error.localizedDescription
    }
  }

  func disconnect() async {
    do {
      try await wearables.startUnregistration()
    } catch {
      lastError = error.localizedDescription
    }
  }

  /// Retour depuis l'appli Meta AI.
  func handleURL(_ url: URL) async {
    guard
      let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
      components.queryItems?.contains(where: { $0.name == "metaWearablesAction" }) == true
    else { return }
    do {
      _ = try await wearables.handleUrl(url)
    } catch {
      lastError = error.localizedDescription
    }
    await refreshCameraPermission()
  }

  func refreshCameraPermission() async {
    guard isRegistered else {
      cameraPermissionGranted = false
      return
    }
    do {
      cameraPermissionGranted = try await wearables.checkPermissionStatus(.camera) == .granted
    } catch {
      cameraPermissionGranted = false
    }
  }

  /// Ouvre l'appli Meta AI pour autoriser la caméra (choisis « Toujours autoriser »).
  func requestCameraPermission() async {
    do {
      cameraPermissionGranted = try await wearables.requestPermission(.camera) == .granted
    } catch {
      lastError = error.localizedDescription
    }
  }

  // MARK: - Session avec les lunettes

  /// Démarre (ou réutilise) la session avec les lunettes. Rend `true` si elle est prête.
  private func ensureSession(timeout: TimeInterval = 10) async -> Bool {
    if let session, sessionState == .started, session.state == .started {
      return true
    }
    if session != nil, sessionState == .starting || sessionState == .paused {
      // Déjà en cours : on attend juste.
      let waiter = Waiter<Bool>()
      sessionStartWaiter = waiter
      return await waiter.wait(timeout: timeout) ?? false
    }

    closeSession()
    do {
      let newSession = try wearables.createSession(deviceSelector: selector)
      session = newSession
      let waiter = Waiter<Bool>()
      sessionStartWaiter = waiter
      // On écoute AVANT start() pour ne rater aucun changement d'état.
      newSession.statePublisher.listen { [weak self] state in
        Task { @MainActor in self?.handleSessionState(state) }
      }.store(in: sessionTokens)
      newSession.errorPublisher.listen { [weak self] error in
        Task { @MainActor in self?.lastError = error.localizedDescription }
      }.store(in: sessionTokens)
      sessionState = .starting
      try newSession.start()
      return await waiter.wait(timeout: timeout) ?? false
    } catch {
      lastError = error.localizedDescription
      closeSession()
      return false
    }
  }

  private func handleSessionState(_ state: DeviceSessionState) {
    sessionState = state
    switch state {
    case .started:
      sessionStartWaiter?.fulfill(true)
    case .stopped:
      sessionStartWaiter?.fulfill(false)
      cameraTokens.clear()
      camera = nil
      sessionTokens.clear()
      session = nil
    default:
      break
    }
  }

  private func closeSession() {
    camera?.stop()
    camera = nil
    cameraTokens.clear()
    session?.stop()
    session = nil
    sessionTokens.clear()
    sessionState = .idle
  }

  // MARK: - Caméra

  /// Allume la caméra des lunettes en avance (pendant que tu parles) pour que
  /// l'image soit prête quand tu as fini. Sans effet si pas de lunettes / pas d'autorisation.
  func prepareCamera() async {
    guard isRegistered, hasActiveDevice else { return }
    if !cameraPermissionGranted { await refreshCameraPermission() }
    guard cameraPermissionGranted, camera == nil else { return }
    guard await ensureSession(), let session else { return }

    // Basse cadence = moins de compression Bluetooth = images plus nettes.
    let config = StreamConfiguration(videoCodec: .raw, resolution: .medium, frameRate: 7)
    do {
      guard let newCamera = try session.addCamera(config: config) else { return }
      camera = newCamera
      frameStore.reset()
      let firstFrame = Waiter<Bool>()
      firstFrameWaiter = firstFrame
      let store = frameStore
      let stream = newCamera.stream

      stream.videoFramePublisher.listen { frame in
        guard let image = frame.makeUIImage() else { return }
        store.set(image)
        firstFrame.fulfill(true)
      }.store(in: cameraTokens)

      stream.photoDataPublisher.listen { [weak self] photo in
        Task { @MainActor in self?.photoWaiter?.fulfill(photo.data) }
      }.store(in: cameraTokens)

      stream.statePublisher.listen { [weak self] state in
        Task { @MainActor in
          if state == .stopped { self?.camera = nil }
        }
      }.store(in: cameraTokens)

      stream.errorPublisher.listen { [weak self] error in
        Task { @MainActor in self?.lastError = error.localizedDescription }
      }.store(in: cameraTokens)

      stream.start()
    } catch {
      lastError = error.localizedDescription
      camera = nil
    }
  }

  /// Récupère ce que tu vois maintenant, en JPEG prêt pour Claude.
  /// Essaie d'abord une vraie photo (plus nette, utile pour lire du texte),
  /// sinon prend la dernière image du flux vidéo.
  func grabImage() async -> Data? {
    guard let camera else { return nil }

    if frameStore.latest() == nil, let firstFrameWaiter {
      _ = await firstFrameWaiter.wait(timeout: 6)
    }

    var image: UIImage?
    if camera.stream.state == .streaming {
      let waiter = Waiter<Data>()
      photoWaiter = waiter
      if camera.stream.capturePhoto(format: .jpeg), let data = await waiter.wait(timeout: 5) {
        image = UIImage(data: data)
      }
      photoWaiter = nil
    }
    if image == nil {
      image = frameStore.latest()
    }
    guard let image else { return nil }
    lastImage = image
    return image.jpegForClaude()
  }

  /// Éteint la caméra (garde la session pour aller plus vite la prochaine fois).
  func stopCamera() {
    firstFrameWaiter?.cancel()
    firstFrameWaiter = nil
    photoWaiter?.cancel()
    photoWaiter = nil
    camera?.stop()
    camera = nil
    cameraTokens.clear()
  }

  // MARK: - « Hey Meta, lance … »

  private func startVoiceLaunchListening(devices: [DeviceIdentifier]) {
    guard let device = devices.first else {
      voiceLaunchListening = false
      return
    }
    guard device != voiceDevice || voiceStream == nil else { return }
    do {
      let stream: VoiceInvocationsStream
      if let existing = voiceStream {
        stream = existing
      } else {
        stream = try VoiceInvocationsStream(wearables: wearables)
        // Écouteurs posés AVANT start().
        stream.invocationsPublisher.listen { [weak self] invocation in
          guard let launch = invocation as? LaunchApp else { return }
          Task {
            _ = await launch.responseHandle.sendSuccess(actionOutput: nil)
          }
          Task { @MainActor in self?.onVoiceLaunch?() }
        }.store(in: voiceTokens)
        stream.errorPublisher.listen { error in
          NSLog("[LunettesClaude] Hey Meta : \(error.description)")
        }.store(in: voiceTokens)
        voiceStream = stream
      }
      try stream.start(deviceIdentifier: device)
      voiceDevice = device
      voiceLaunchListening = true
    } catch {
      // Normal tant que le lancement vocal n'est pas configuré dans le Developer Center.
      NSLog("[LunettesClaude] Lancement vocal indisponible : \(error.localizedDescription)")
      voiceLaunchListening = false
    }
  }
}
