import MWDATCore
import SwiftUI

extension Color {
  static let claude = Color(red: 0.85, green: 0.47, blue: 0.34)
  static let card = Color.white.opacity(0.06)
}

struct ContentView: View {
  var glasses: GlassesManager
  var assistant: Assistant
  @State private var showSettings = false
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 20) {
          if !setupDone {
            SetupCard(glasses: glasses, assistant: assistant, showSettings: $showSettings)
          } else {
            StatusRow(glasses: glasses)
          }

          TalkButton(assistant: assistant)
            .padding(.vertical, 8)

          if let error = assistant.errorMessage ?? glasses.lastError {
            Text(error)
              .font(.footnote)
              .foregroundStyle(.orange)
              .multilineTextAlignment(.center)
              .frame(maxWidth: .infinity)
              .padding(12)
              .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
              .onTapGesture {
                assistant.errorMessage = nil
                glasses.lastError = nil
              }
          }

          ConversationCard(glasses: glasses, assistant: assistant)
        }
        .padding(16)
      }
      .background(Color.black)
      .navigationTitle("Claude Lunettes")
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            showSettings = true
          } label: {
            Image(systemName: "gearshape")
          }
        }
      }
      .sheet(isPresented: $showSettings) {
        SettingsView(glasses: glasses, assistant: assistant)
      }
    }
    .tint(.claude)
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        Task { await glasses.refreshCameraPermission() }
      }
    }
  }

  private var setupDone: Bool {
    glasses.isRegistered && glasses.cameraPermissionGranted && assistant.micAndSpeechAllowed && assistant.hasAPIKey
  }
}

// MARK: - Bouton principal

struct TalkButton: View {
  var assistant: Assistant

  var body: some View {
    VStack(spacing: 14) {
      Button {
        assistant.toggle()
      } label: {
        ZStack {
          Circle()
            .fill(assistant.isActive ? Color.claude : Color.card)
            .frame(width: 170, height: 170)
            .overlay(Circle().stroke(Color.claude, lineWidth: 3))
            .shadow(color: Color.claude.opacity(assistant.isActive ? 0.6 : 0), radius: 24)
          Image(systemName: icon)
            .font(.system(size: 56, weight: .semibold))
            .foregroundStyle(assistant.isActive ? Color.black : Color.claude)
            .symbolEffect(.pulse, isActive: assistant.phase == .listening)
        }
      }
      .buttonStyle(.plain)
      .accessibilityLabel(assistant.isActive ? "Arrêter" : "Parler à Claude")

      Text(assistant.isActive ? assistant.phase.label : "Appuie pour parler")
        .font(.headline)
      if assistant.isActive {
        Text("Touche à nouveau pour arrêter")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
  }

  private var icon: String {
    switch assistant.phase {
    case .idle: return "mic.fill"
    case .starting: return "eyeglasses"
    case .listening: return "waveform"
    case .looking: return "eye.fill"
    case .thinking: return "sparkles"
    case .speaking: return "speaker.wave.2.fill"
    }
  }
}

// MARK: - Dernier échange

struct ConversationCard: View {
  var glasses: GlassesManager
  var assistant: Assistant

  var body: some View {
    if !assistant.heard.isEmpty || !assistant.answer.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        if !assistant.heard.isEmpty {
          Label {
            Text(assistant.heard)
          } icon: {
            Image(systemName: "person.fill")
          }
          .foregroundStyle(.secondary)
        }
        if let image = glasses.lastImage, assistant.phase != .listening {
          Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 180)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        if !assistant.answer.isEmpty {
          Label {
            Text(assistant.answer)
          } icon: {
            Image(systemName: "sparkle")
              .foregroundStyle(Color.claude)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(16)
      .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
    }
  }
}

// MARK: - État des lunettes (une fois tout configuré)

struct StatusRow: View {
  var glasses: GlassesManager

  var body: some View {
    HStack(spacing: 16) {
      pill(glasses.hasActiveDevice ? "Lunettes OK" : "Lunettes ?", ok: glasses.hasActiveDevice, icon: "eyeglasses")
      pill(glasses.voiceLaunchListening ? "Hey Meta OK" : "Hey Meta off", ok: glasses.voiceLaunchListening, icon: "waveform")
    }
  }

  private func pill(_ text: String, ok: Bool, icon: String) -> some View {
    Label(text, systemImage: icon)
      .font(.caption.weight(.semibold))
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background((ok ? Color.green : Color.gray).opacity(0.18), in: Capsule())
      .foregroundStyle(ok ? Color.green : Color.secondary)
  }
}

// MARK: - Première configuration

struct SetupCard: View {
  var glasses: GlassesManager
  var assistant: Assistant
  @Binding var showSettings: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Mise en route")
        .font(.title3.bold())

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
        4, "Ta clé API Claude",
        detail: "À créer sur console.anthropic.com.",
        done: assistant.hasAPIKey,
        button: "Ajouter"
      ) {
        showSettings = true
      }
    }
    .padding(16)
    .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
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
