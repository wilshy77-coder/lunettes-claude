import SwiftUI

struct SettingsView: View {
  var glasses: GlassesManager
  @Bindable var assistant: Assistant
  @Environment(\.dismiss) private var dismiss
  @State private var keyDraft = ""

  var body: some View {
    NavigationStack {
      Form {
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
          Text("La clé reste dans le trousseau chiffré de ton iPhone. Tu paies à l'usage : moins d'un centime par question avec Sonnet, plus 1 centime par recherche web.")
        }

        Section("Modèle") {
          Picker("Modèle", selection: $assistant.model) {
            ForEach(ClaudeModel.allCases) { model in
              Text(model.label).tag(model)
            }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        }

        Section {
          Toggle("Regarder avec la caméra des lunettes", isOn: $assistant.useCamera)
          Toggle("Recherche web", isOn: $assistant.webSearch)
          Toggle("Mode conversation", isOn: $assistant.conversationMode)
        } header: {
          Text("Options")
        } footer: {
          Text("Mode conversation : après chaque réponse, Claude t'écoute encore quelques secondes pour une question de suivi. Dis « c'est tout » pour arrêter.")
        }

        Section {
          LabeledContent("Enregistrement Meta AI", value: glasses.isRegistered ? "OK" : "Non")
          LabeledContent("Lunettes détectées", value: glasses.hasActiveDevice ? "Oui" : "Non")
          LabeledContent("Caméra autorisée", value: glasses.cameraPermissionGranted ? "Oui" : "Non")
          LabeledContent("« Hey Meta, lance… »", value: glasses.voiceLaunchListening ? "Prêt" : "Pas configuré")
          if glasses.isRegistered {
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
      }
      .navigationTitle("Réglages")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("OK") { dismiss() }
        }
      }
    }
    .onDisappear {
      assistant.saveSettings()
    }
  }
}
