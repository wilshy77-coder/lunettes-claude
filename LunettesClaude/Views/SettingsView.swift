import SwiftUI

struct SettingsView: View {
  var glasses: GlassesManager
  @Bindable var assistant: Assistant
  @Environment(\.dismiss) private var dismiss
  @State private var keyDraft = ""
  @State private var confirmClear = false
  private let voices = Speaker.frenchVoices()

  var body: some View {
    NavigationStack {
      Form {
        // MARK: Intelligence
        Section {
          Picker("Moteur", selection: $assistant.provider) {
            ForEach(AIProvider.allCases) { provider in
              Text(provider.label).tag(provider)
            }
          }
          .pickerStyle(.segmented)

          providerStatus
        } header: {
          Text("Intelligence")
        } footer: {
          Text(assistant.provider.footer)
        }

        if assistant.provider == .claude {
          Section {
            SecureField(assistant.hasAPIKey ? "Clé enregistrée (colle une autre pour la changer)" : "sk-ant-…", text: $keyDraft)
              .textInputAutocapitalization(.never)
              .autocorrectionDisabled()
            Button("Enregistrer la clé") {
              assistant.setAPIKey(keyDraft)
              keyDraft = ""
            }
            .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
            if assistant.hasAPIKey {
              Button("Supprimer la clé", role: .destructive) {
                assistant.setAPIKey("")
              }
            }
            Link("Créer une clé sur console.anthropic.com", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
          } header: {
            Text("Clé API Claude")
          } footer: {
            Text("La clé reste dans le trousseau chiffré de ton iPhone. Sans clé, l'appli bascule toute seule sur Apple Intelligence s'il est disponible.")
          }

          Section("Modèle Claude") {
            Picker("Modèle", selection: $assistant.model) {
              ForEach(ClaudeModel.allCases) { model in
                Text(model.label).tag(model)
              }
            }
            .pickerStyle(.inline)
            .labelsHidden()
          }
        }

        // MARK: Voix
        Section {
          VStack(alignment: .leading, spacing: 6) {
            Text("Vitesse de lecture")
            Slider(value: $assistant.speechRate, in: 0.40...0.62) {
              Text("Vitesse")
            } minimumValueLabel: {
              Image(systemName: "tortoise.fill").foregroundStyle(.secondary)
            } maximumValueLabel: {
              Image(systemName: "hare.fill").foregroundStyle(.secondary)
            }
          }
          Picker("Voix", selection: $assistant.voiceID) {
            Text("Automatique (la meilleure)").tag("")
            ForEach(voices) { voice in
              Text(voice.name).tag(voice.id)
            }
          }
          Button {
            assistant.saveSettings()
            assistant.previewVoice()
          } label: {
            Label("Écouter un exemple", systemImage: "play.circle.fill")
          }
          .disabled(assistant.isActive)
        } header: {
          Text("Voix")
        } footer: {
          Text("Pour une voix bien plus naturelle, télécharge une voix française « premium » dans Réglages › Accessibilité › Contenu énoncé › Voix › Français.")
        }

        // MARK: Options
        Section {
          Toggle("Regarder avec la caméra des lunettes", isOn: $assistant.useCamera)
          Toggle("Recherche web (Claude)", isOn: $assistant.webSearch)
          Toggle("Mode conversation", isOn: $assistant.conversationMode)
        } header: {
          Text("Options")
        } footer: {
          Text("Mode conversation : après chaque réponse, l'assistant t'écoute encore quelques secondes pour une question de suivi. Dis « c'est tout » pour arrêter.")
        }

        // MARK: Lunettes
        Section {
          LabeledContent("Enregistrement Meta AI", value: glasses.isRegistered ? "OK" : "Non")
          LabeledContent("Lunettes détectées", value: glasses.hasActiveDevice ? "Oui" : "Non")
          LabeledContent("Caméra autorisée", value: glasses.cameraPermissionGranted ? "Oui" : "Non")
          LabeledContent("« Hey Meta, lance… »", value: glasses.voiceLaunchListening ? "Prêt" : "Pas configuré")
          if glasses.isRegistered {
            if !glasses.cameraPermissionGranted {
              Button("Autoriser la caméra") {
                Task { await glasses.requestCameraPermission() }
              }
            }
            Button("Déconnecter l'appli des lunettes", role: .destructive) {
              Task { await glasses.disconnect() }
            }
          } else {
            Button("Connecter mes lunettes") {
              Task { await glasses.connect() }
            }
          }
        } header: {
          Text("Lunettes")
        }

        // MARK: Historique
        Section {
          LabeledContent("Échanges enregistrés", value: "\(assistant.history.entries.count)")
          Button("Effacer l'historique", role: .destructive) {
            confirmClear = true
          }
          .disabled(assistant.history.entries.isEmpty)
        } header: {
          Text("Historique")
        } footer: {
          Text("L'historique reste sur ton iPhone. Rien n'est envoyé ailleurs.")
        }

        // MARK: Raccourcis
        Section {
          Text("Dis « Dis Siri, parler à Claude Lunettes », ou ajoute les actions « Parler à Claude », « Lis-moi ce que je vois » et « Décris ce que je vois » au bouton Action ou à Toucher le dos (Réglages › Accessibilité › Toucher).")
            .font(.footnote)
            .foregroundStyle(.secondary)
        } header: {
          Text("Raccourcis")
        }
      }
      .navigationTitle("Réglages")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("OK") { dismiss() }
        }
      }
      .confirmationDialog("Effacer tout l'historique ?", isPresented: $confirmClear, titleVisibility: .visible) {
        Button("Tout effacer", role: .destructive) {
          assistant.history.clear()
        }
      }
    }
    .tint(.claude)
    .onAppear {
      assistant.refreshAppleStatus()
    }
    .onDisappear {
      assistant.saveSettings()
    }
  }

  @ViewBuilder
  private var providerStatus: some View {
    switch assistant.provider {
    case .apple:
      let ready = assistant.appleStatus.isReady
      Label(assistant.appleStatus.explanation, systemImage: ready ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
        .font(.subheadline)
        .foregroundStyle(ready ? Color.green : Color.orange)
    case .claude:
      if assistant.hasAPIKey {
        Label("Clé API enregistrée, Claude est prêt.", systemImage: "checkmark.circle.fill")
          .font(.subheadline)
          .foregroundStyle(Color.green)
      } else if assistant.appleStatus.isReady {
        Label("Pas de clé : en attendant, Apple Intelligence répond à sa place.", systemImage: "info.circle.fill")
          .font(.subheadline)
          .foregroundStyle(Color.orange)
      } else {
        Label("Ajoute une clé API ci-dessous pour utiliser Claude.", systemImage: "key.fill")
          .font(.subheadline)
          .foregroundStyle(Color.orange)
      }
    }
  }
}
