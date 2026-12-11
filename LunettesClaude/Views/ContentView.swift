import SwiftUI

// MARK: - Couleurs

extension Color {
  static let claude = Color(red: 0.85, green: 0.47, blue: 0.34)
  static let claudeLight = Color(red: 0.97, green: 0.70, blue: 0.56)
  static let ink = Color(red: 0.055, green: 0.05, blue: 0.048)
  static let card = Color.white.opacity(0.07)
}

extension Assistant.Phase {
  var color: Color {
    switch self {
    case .idle: return .claude
    case .starting: return Color(white: 0.6)
    case .listening: return Color(red: 0.38, green: 0.72, blue: 1.0)
    case .looking: return Color(red: 0.66, green: 0.52, blue: 1.0)
    case .thinking: return .claudeLight
    case .speaking: return .claude
    }
  }

  var icon: String {
    switch self {
    case .idle: return "mic.fill"
    case .starting: return "eyeglasses"
    case .listening: return "waveform"
    case .looking: return "eye.fill"
    case .thinking: return "sparkles"
    case .speaking: return "speaker.wave.2.fill"
    }
  }
}

// MARK: - Écran principal

struct ContentView: View {
  var glasses: GlassesManager
  var assistant: Assistant
  @State private var showSettings = false
  @State private var showHistory = false
  @State private var showKeyboard = false
  @State private var draft = ""
  @FocusState private var typing: Bool
  @AppStorage("setupHidden") private var setupHidden = false
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 16) {
            if !setupDone && !setupHidden {
              SetupCard(glasses: glasses, assistant: assistant, showSettings: $showSettings, hidden: $setupHidden)
            }

            StatusStrip(glasses: glasses, assistant: assistant, showSettings: $showSettings)

            if let error = assistant.errorMessage ?? glasses.lastError {
              ErrorBanner(text: error) {
                assistant.errorMessage = nil
                glasses.lastError = nil
              }
            }

            if assistant.bubbles.isEmpty && assistant.heard.isEmpty {
              WelcomeView(assistant: assistant)
            } else {
              ConversationView(assistant: assistant)
            }

            Color.clear.frame(height: 1).id("bottom")
          }
          .padding(.horizontal, 16)
          .padding(.top, 4)
          .padding(.bottom, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: scrollToken) { _, _ in
          withAnimation(.easeOut(duration: 0.25)) {
            proxy.scrollTo("bottom", anchor: .bottom)
          }
        }
      }
      .background {
        BackgroundGlow(color: assistant.phase.color, active: assistant.isActive)
          .ignoresSafeArea()
      }
      .safeAreaInset(edge: .bottom) {
        ControlDock(assistant: assistant, draft: $draft, showKeyboard: $showKeyboard, focus: $typing)
      }
      .navigationBarTitleDisplayMode(.inline)
      .toolbarBackground(.hidden, for: .navigationBar)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button {
            showHistory = true
          } label: {
            Image(systemName: "clock.arrow.circlepath")
          }
          .accessibilityLabel("Historique")
        }
        ToolbarItem(placement: .principal) {
          VStack(spacing: 1) {
            Text("Claude Lunettes")
              .font(.headline)
            Text(assistant.engineLabel)
              .font(.caption2.weight(.medium))
              .foregroundStyle(.secondary)
          }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
          Button {
            withAnimation { assistant.newConversation() }
          } label: {
            Image(systemName: "square.and.pencil")
          }
          .disabled(assistant.isActive || assistant.bubbles.isEmpty)
          .accessibilityLabel("Nouvelle conversation")

          Button {
            showSettings = true
          } label: {
            Image(systemName: "gearshape")
          }
          .accessibilityLabel("Réglages")
        }
      }
      .sheet(isPresented: $showSettings) {
        SettingsView(glasses: glasses, assistant: assistant)
      }
      .sheet(isPresented: $showHistory) {
        HistoryView(assistant: assistant)
      }
    }
    .tint(.claude)
    .sensoryFeedback(.impact(weight: .light), trigger: assistant.phase)
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        assistant.refreshAppleStatus()
        Task { await glasses.refreshCameraPermission() }
      }
    }
  }

  private var setupDone: Bool {
    glasses.isRegistered && glasses.cameraPermissionGranted && assistant.micAndSpeechAllowed
      && assistant.effectiveProvider != nil
  }

  /// Change dès qu'un texte arrive : on fait défiler jusqu'en bas.
  private var scrollToken: Int {
    assistant.bubbles.count * 100_000 + (assistant.bubbles.last?.text.count ?? 0) + assistant.heard.count
  }
}

// MARK: - Fond

struct BackgroundGlow: View {
  var color: Color
  var active: Bool

  var body: some View {
    ZStack {
      Color.ink
      RadialGradient(
        colors: [color.opacity(active ? 0.32 : 0.16), .clear],
        center: .bottom, startRadius: 20, endRadius: 560
      )
      RadialGradient(
        colors: [Color.claude.opacity(0.10), .clear],
        center: .topTrailing, startRadius: 0, endRadius: 420
      )
    }
    .animation(.easeInOut(duration: 0.6), value: active)
    .animation(.easeInOut(duration: 0.6), value: color)
  }
}

// MARK: - Orbe (bouton principal)

struct Orb: View {
  var phase: Assistant.Phase
  var active: Bool
  var size: CGFloat

  var body: some View {
    TimelineView(.animation(minimumInterval: nil, paused: !active)) { context in
      let time = context.date.timeIntervalSinceReferenceDate
      let speed: Double = phase == .listening ? 4.0 : (phase == .thinking ? 6.0 : 2.4)
      let pulse = active ? (sin(time * speed) + 1) / 2 : 0
      let color = phase.color

      ZStack {
        Circle()
          .fill(color.opacity(active ? 0.35 : 0.18))
          .frame(width: size * (1.28 + 0.18 * pulse), height: size * (1.28 + 0.18 * pulse))
          .blur(radius: 18)

        Circle()
          .fill(
            AngularGradient(
              colors: [color, .claudeLight, color.opacity(0.75), color],
              center: .center,
              angle: .degrees(active ? time * 60 : 0)
            )
          )
          .overlay(
            Circle().fill(
              RadialGradient(
                colors: [.white.opacity(0.38), .clear],
                center: .topLeading, startRadius: 2, endRadius: size * 0.85
              )
            )
          )
          .overlay(Circle().stroke(.white.opacity(0.18), lineWidth: 1))
          .frame(width: size, height: size)
          .scaleEffect(1 + 0.05 * pulse)
          .shadow(color: color.opacity(0.5), radius: active ? 20 : 8)

        Image(systemName: active ? phase.icon : "mic.fill")
          .font(.system(size: size * 0.32, weight: .semibold))
          .foregroundStyle(.white)
          .contentTransition(.symbolEffect(.replace))
      }
    }
    .frame(width: size * 1.3, height: size * 1.3)
  }
}

struct PressScale: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.92 : 1)
      .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
  }
}

// MARK: - Barre de commandes (en bas, sous le pouce)

struct ControlDock: View {
  var assistant: Assistant
  @Binding var draft: String
  @Binding var showKeyboard: Bool
  var focus: FocusState<Bool>.Binding

  var body: some View {
    VStack(spacing: 12) {
      PersonaChips(assistant: assistant)

      HStack(alignment: .center) {
        SideButton(icon: "camera.viewfinder", title: assistant.persona.quickLabel) {
          assistant.quickAction()
        }
        .disabled(assistant.isActive)

        Spacer()

        VStack(spacing: 4) {
          Button {
            assistant.toggle()
          } label: {
            Orb(phase: assistant.phase, active: assistant.isActive, size: 84)
          }
          .buttonStyle(PressScale())
          .accessibilityLabel(assistant.isActive ? "Arrêter" : "Parler")

          Text(assistant.isActive ? assistant.phase.label : "Touche pour parler")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(assistant.isActive ? assistant.phase.color : Color.secondary)
            .contentTransition(.opacity)
            .animation(.easeInOut, value: assistant.phase)
        }

        Spacer()

        SideButton(icon: showKeyboard ? "keyboard.chevron.compact.down" : "keyboard", title: showKeyboard ? "Fermer" : "Écrire") {
          withAnimation(.snappy) { showKeyboard.toggle() }
          focus.wrappedValue = showKeyboard
        }
      }

      if showKeyboard {
        HStack(spacing: 8) {
          TextField("Écris ta question…", text: $draft)
            .focused(focus)
            .submitLabel(.send)
            .onSubmit(send)
          Button(action: send) {
            Image(systemName: "arrow.up.circle.fill")
              .font(.system(size: 30))
          }
          .disabled(trimmedDraft.isEmpty || assistant.isActive)
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.08), in: Capsule())
        .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .padding(.horizontal, 14)
    .padding(.top, 12)
    .padding(.bottom, 10)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Color.white.opacity(0.08)))
    .padding(.horizontal, 10)
    .padding(.bottom, 4)
  }

  private var trimmedDraft: String {
    draft.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func send() {
    guard !trimmedDraft.isEmpty, !assistant.isActive else { return }
    assistant.ask(trimmedDraft)
    draft = ""
    focus.wrappedValue = false
  }
}

struct SideButton: View {
  var icon: String
  var title: String
  var action: () -> Void
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        Image(systemName: icon)
          .font(.system(size: 20, weight: .semibold))
          .frame(width: 54, height: 54)
          .background(Color.white.opacity(0.09), in: Circle())
        Text(title)
          .font(.caption2.weight(.semibold))
          .lineLimit(1)
      }
      .frame(width: 72)
      .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.5))
    }
    .buttonStyle(PressScale())
  }
}

// MARK: - Choix du mode

struct PersonaChips: View {
  var assistant: Assistant

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(Persona.allCases) { persona in
          let selected = assistant.persona == persona
          Button {
            withAnimation(.snappy) { assistant.persona = persona }
            assistant.saveSettings()
          } label: {
            Label(persona.label, systemImage: persona.icon)
              .font(.footnote.weight(.semibold))
              .padding(.horizontal, 12)
              .padding(.vertical, 8)
              .background(selected ? Color.claude : Color.white.opacity(0.08), in: Capsule())
              .foregroundStyle(selected ? Color.black : Color.primary)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 2)
    }
    .sensoryFeedback(.selection, trigger: assistant.persona)
  }
}

// MARK: - État (lunettes, caméra, Hey Meta)

struct StatusStrip: View {
  var glasses: GlassesManager
  @Bindable var assistant: Assistant
  @Binding var showSettings: Bool

  var body: some View {
    HStack(spacing: 8) {
      pill(glasses.hasActiveDevice ? "Lunettes" : "Pas de lunettes", icon: "eyeglasses", ok: glasses.hasActiveDevice) {
        showSettings = true
      }
      pill(assistant.useCamera ? "Caméra" : "Caméra off", icon: assistant.useCamera ? "camera.fill" : "camera", ok: assistant.useCamera) {
        assistant.useCamera.toggle()
        assistant.saveSettings()
      }
      if glasses.voiceLaunchListening {
        pill("Hey Meta", icon: "waveform", ok: true) {}
      }
      Spacer(minLength: 0)
    }
  }

  private func pill(_ text: String, icon: String, ok: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(text, systemImage: icon)
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background((ok ? Color.green : Color.white).opacity(ok ? 0.16 : 0.07), in: Capsule())
        .foregroundStyle(ok ? Color.green : Color.secondary)
    }
    .buttonStyle(.plain)
  }
}

struct ErrorBanner: View {
  var text: String
  var dismiss: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(.orange)
      Text(text)
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(action: dismiss) {
        Image(systemName: "xmark")
          .font(.caption.bold())
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.plain)
    }
    .padding(12)
    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

// MARK: - Accueil (pas encore de conversation)

struct WelcomeView: View {
  var assistant: Assistant

  var body: some View {
    VStack(spacing: 16) {
      Image(systemName: assistant.persona.icon)
        .font(.system(size: 30, weight: .semibold))
        .foregroundStyle(Color.claude)
        .frame(width: 70, height: 70)
        .background(Color.claude.opacity(0.14), in: Circle())
        .contentTransition(.symbolEffect(.replace))

      VStack(spacing: 6) {
        Text(assistant.persona.label)
          .font(.title2.bold())
        Text(assistant.persona.tagline)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
      }

      VStack(spacing: 8) {
        ForEach(assistant.persona.suggestions, id: \.self) { suggestion in
          Button {
            assistant.ask(suggestion)
          } label: {
            HStack {
              Text(suggestion)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
              Spacer()
              Image(systemName: "arrow.up.right")
                .font(.caption.bold())
                .foregroundStyle(Color.claude)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          }
          .buttonStyle(.plain)
          .disabled(assistant.isActive)
        }
      }
      .padding(.top, 4)
    }
    .padding(.top, 20)
    .animation(.snappy, value: assistant.persona)
  }
}

// MARK: - Conversation en bulles

struct ConversationView: View {
  var assistant: Assistant

  var body: some View {
    LazyVStack(spacing: 12) {
      ForEach(assistant.bubbles) { bubble in
        BubbleView(bubble: bubble, assistant: assistant)
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }
      if assistant.phase == .listening && !assistant.heard.isEmpty {
        BubbleView(bubble: ChatBubble(role: .user, text: assistant.heard), assistant: assistant, live: true)
      }
    }
    .animation(.snappy, value: assistant.bubbles.count)
  }
}

struct BubbleView: View {
  var bubble: ChatBubble
  var assistant: Assistant
  var live = false

  var body: some View {
    if bubble.role == .user {
      HStack {
        Spacer(minLength: 48)
        VStack(alignment: .trailing, spacing: 6) {
          if let image = bubble.image {
            Image(uiImage: image)
              .resizable()
              .scaledToFill()
              .frame(width: 200, height: 140)
              .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          }
          Text(bubble.text)
            .font(.body)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.claude.opacity(live ? 0.35 : 0.85), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .foregroundStyle(.white)
        }
      }
    } else {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "sparkle")
          .font(.system(size: 13, weight: .bold))
          .foregroundStyle(bubble.isError ? Color.orange : Color.claude)
          .frame(width: 28, height: 28)
          .background((bubble.isError ? Color.orange : Color.claude).opacity(0.15), in: Circle())

        Group {
          if bubble.text.isEmpty {
            TypingDots()
          } else {
            Text(bubble.text)
              .font(.body)
              .foregroundStyle(bubble.isError ? Color.orange : Color.primary)
              .textSelection(.enabled)
          }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contextMenu {
          if !bubble.text.isEmpty && !bubble.isError {
            Button("Copier", systemImage: "doc.on.doc") {
              UIPasteboard.general.string = bubble.text
            }
            Button("Relire à voix haute", systemImage: "speaker.wave.2") {
              assistant.speak(bubble.text)
            }
            ShareLink(item: bubble.text) {
              Label("Partager", systemImage: "square.and.arrow.up")
            }
          }
        }

        Spacer(minLength: 32)
      }
    }
  }
}

struct TypingDots: View {
  var body: some View {
    TimelineView(.animation) { context in
      let time = context.date.timeIntervalSinceReferenceDate
      HStack(spacing: 5) {
        ForEach(0..<3, id: \.self) { index in
          Circle()
            .fill(Color.secondary)
            .frame(width: 7, height: 7)
            .opacity(0.35 + 0.65 * (sin(time * 5 - Double(index) * 0.7) + 1) / 2)
        }
      }
      .padding(.vertical, 6)
    }
  }
}

// MARK: - Première configuration

struct SetupCard: View {
  var glasses: GlassesManager
  var assistant: Assistant
  @Binding var showSettings: Bool
  @Binding var hidden: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Mise en route")
          .font(.title3.bold())
        Spacer()
        Text("\(doneCount)/4")
          .font(.caption.weight(.bold))
          .foregroundStyle(Color.claude)
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .background(Color.claude.opacity(0.15), in: Capsule())
      }

      ProgressView(value: Double(doneCount), total: 4)
        .tint(.claude)

      step(
        1, "Relier l'appli à tes lunettes",
        detail: "Ouvre l'appli Meta AI pour valider.",
        done: glasses.isRegistered,
        button: "Connecter"
      ) {
        Task { await glasses.connect() }
      }
      step(
        2, "Autoriser la caméra des lunettes",
        detail: "Choisis « Toujours autoriser » dans Meta AI.",
        done: glasses.cameraPermissionGranted,
        button: glasses.isRegistered ? "Autoriser" : nil
      ) {
        Task { await glasses.requestCameraPermission() }
      }
      step(
        3, "Micro et reconnaissance vocale",
        detail: "Pour comprendre ta question.",
        done: assistant.micAndSpeechAllowed,
        button: "Autoriser"
      ) {
        Task { await assistant.requestMicAndSpeech() }
      }
      step(
        4, "Choisir ton IA",
        detail: "Apple Intelligence (gratuit) ou Claude (clé API).",
        done: assistant.effectiveProvider != nil,
        button: "Choisir"
      ) {
        showSettings = true
      }

      Button("Masquer pour l'instant") {
        withAnimation { hidden = true }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .center)
    }
    .padding(16)
    .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
  }

  private var doneCount: Int {
    [glasses.isRegistered, glasses.cameraPermissionGranted, assistant.micAndSpeechAllowed, assistant.effectiveProvider != nil]
      .filter { $0 }.count
  }

  private func step(
    _ number: Int, _ title: String, detail: String, done: Bool, button: String?,
    action: @escaping () -> Void
  ) -> some View {
    HStack(alignment: .center, spacing: 12) {
      ZStack {
        Circle()
          .fill(done ? Color.green.opacity(0.2) : Color.claude.opacity(0.15))
          .frame(width: 30, height: 30)
        if done {
          Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.green)
        } else {
          Text("\(number)").font(.caption.bold()).foregroundStyle(Color.claude)
        }
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.subheadline.weight(.semibold))
        Text(detail).font(.caption).foregroundStyle(.secondary)
      }
      Spacer()
      if !done, let button {
        Button(button, action: action)
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
      }
    }
  }
}
