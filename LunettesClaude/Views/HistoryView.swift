import SwiftUI

struct HistoryView: View {
  var assistant: Assistant
  @Environment(\.dismiss) private var dismiss
  @State private var search = ""
  @State private var confirmClear = false

  private var history: HistoryStore { assistant.history }

  private var filtered: [HistoryEntry] {
    guard !search.isEmpty else { return history.entries }
    return history.entries.filter {
      $0.question.localizedCaseInsensitiveContains(search) || $0.answer.localizedCaseInsensitiveContains(search)
    }
  }

  var body: some View {
    NavigationStack {
      Group {
        if history.entries.isEmpty {
          ContentUnavailableView(
            "Pas encore d'historique",
            systemImage: "clock",
            description: Text("Tes questions et les réponses apparaîtront ici.")
          )
        } else {
          List {
            ForEach(filtered) { entry in
              NavigationLink {
                HistoryDetailView(entry: entry, assistant: assistant)
              } label: {
                HistoryRow(entry: entry)
              }
            }
            .onDelete { offsets in
              let ids = offsets.map { filtered[$0].id }
              history.delete(ids: ids)
            }
          }
          .listStyle(.plain)
          .searchable(text: $search, prompt: "Rechercher")
        }
      }
      .navigationTitle("Historique")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("OK") { dismiss() }
        }
        ToolbarItem(placement: .topBarLeading) {
          if !history.entries.isEmpty {
            Button("Tout effacer", role: .destructive) {
              confirmClear = true
            }
          }
        }
      }
      .confirmationDialog("Effacer tout l'historique ?", isPresented: $confirmClear, titleVisibility: .visible) {
        Button("Tout effacer", role: .destructive) {
          history.clear()
        }
      }
    }
    .tint(.claude)
  }
}

struct HistoryRow: View {
  var entry: HistoryEntry

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      thumbnail
      VStack(alignment: .leading, spacing: 4) {
        Text(entry.question)
          .font(.subheadline.weight(.semibold))
          .lineLimit(2)
        Text(entry.answer)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(2)
        HStack(spacing: 6) {
          Image(systemName: (Persona(rawValue: entry.persona) ?? .assistant).icon)
          Text(entry.date.formatted(.relative(presentation: .named)))
          Text("·")
          Text(entry.engine)
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
      }
    }
    .padding(.vertical, 4)
  }

  @ViewBuilder
  private var thumbnail: some View {
    if let data = entry.thumbnail, let image = UIImage(data: data) {
      Image(uiImage: image)
        .resizable()
        .scaledToFill()
        .frame(width: 48, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    } else {
      Image(systemName: "sparkle")
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(Color.claude)
        .frame(width: 48, height: 48)
        .background(Color.claude.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
  }
}

struct HistoryDetailView: View {
  var entry: HistoryEntry
  var assistant: Assistant

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if let data = entry.thumbnail, let image = UIImage(data: data) {
          Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }

        Label {
          Text(entry.question).font(.headline)
        } icon: {
          Image(systemName: "person.fill").foregroundStyle(Color.claude)
        }

        Text(entry.answer)
          .font(.body)
          .textSelection(.enabled)
          .padding(14)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

        Text("\(entry.date.formatted(date: .complete, time: .shortened)) · \(entry.engine)")
          .font(.caption)
          .foregroundStyle(.secondary)

        HStack(spacing: 12) {
          Button {
            assistant.speak(entry.answer)
          } label: {
            Label("Relire", systemImage: "speaker.wave.2.fill")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .disabled(assistant.isActive)

          ShareLink(item: "\(entry.question)\n\n\(entry.answer)") {
            Label("Partager", systemImage: "square.and.arrow.up")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.bordered)
        }
        .controlSize(.large)
      }
      .padding(16)
    }
    .background(Color.ink.ignoresSafeArea())
    .navigationTitle("Échange")
    .navigationBarTitleDisplayMode(.inline)
  }
}
