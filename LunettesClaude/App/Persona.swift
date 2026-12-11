import Foundation

/// Les « modes » de l'assistant : chacun change sa façon de répondre
/// et propose une action rapide (photo + question toute prête).
enum Persona: String, CaseIterable, Identifiable {
  case assistant, traducteur, lecteur, descripteur, guide, cuisine

  var id: String { rawValue }

  var label: String {
    switch self {
    case .assistant: return "Assistant"
    case .traducteur: return "Traducteur"
    case .lecteur: return "Lis-moi"
    case .descripteur: return "Décris"
    case .guide: return "Guide"
    case .cuisine: return "Cuisine"
    }
  }

  var icon: String {
    switch self {
    case .assistant: return "sparkles"
    case .traducteur: return "character.bubble"
    case .lecteur: return "text.viewfinder"
    case .descripteur: return "eye"
    case .guide: return "map"
    case .cuisine: return "fork.knife"
    }
  }

  var tagline: String {
    switch self {
    case .assistant: return "Pose ta question en regardant ce dont tu parles."
    case .traducteur: return "Je traduis les panneaux, les menus et tes phrases."
    case .lecteur: return "Je te lis le texte que tu as sous les yeux."
    case .descripteur: return "Je te décris ce qu'il y a devant toi."
    case .guide: return "L'histoire et les anecdotes des lieux que tu visites."
    case .cuisine: return "Des idées de recettes et de l'aide pas à pas."
    }
  }

  /// Libellé du bouton d'action rapide.
  var quickLabel: String {
    switch self {
    case .assistant: return "Regarde"
    case .traducteur: return "Traduis"
    case .lecteur: return "Lis"
    case .descripteur: return "Décris"
    case .guide: return "Raconte"
    case .cuisine: return "Recette"
    }
  }

  /// Question envoyée par l'action rapide (toujours avec une photo).
  var quickQuestion: String {
    switch self {
    case .assistant: return "Qu'est-ce que je regarde ?"
    case .traducteur: return "Traduis en français le texte que je vois."
    case .lecteur: return "Lis-moi le texte que je vois."
    case .descripteur: return "Décris-moi ce qu'il y a devant moi."
    case .guide: return "C'est quoi ce lieu ou ce monument devant moi ? Raconte-moi son histoire."
    case .cuisine: return "Qu'est-ce que je peux cuisiner avec ce que je vois ?"
    }
  }

  var suggestions: [String] {
    switch self {
    case .assistant:
      return ["Qu'est-ce que je regarde ?", "Donne-moi une anecdote surprenante", "Aide-moi à écrire un message d'anniversaire"]
    case .traducteur:
      return ["Comment on dit « où est la gare » en anglais ?", "Traduis « merci beaucoup » en japonais", "Traduis ce panneau"]
    case .lecteur:
      return ["Lis-moi ce menu", "Résume ce document", "Qu'est-ce qui est écrit en petit ?"]
    case .descripteur:
      return ["Décris la pièce", "Il y a quelqu'un devant moi ?", "De quelle couleur est ce vêtement ?"]
    case .guide:
      return ["C'est quoi ce bâtiment ?", "Une anecdote sur cette ville", "Que visiter dans le coin ?"]
    case .cuisine:
      return ["Une idée de dîner rapide", "Combien de temps cuire des pâtes ?", "Par quoi remplacer les œufs ?"]
    }
  }

  /// Consignes ajoutées aux instructions de l'IA.
  var instructions: String {
    switch self {
    case .assistant:
      return ""
    case .traducteur:
      return "- Mode traducteur : ton rôle est de traduire. Si la personne te donne une phrase, traduis-la dans la langue demandée "
        + "(anglais par défaut) et donne la prononciation si c'est utile. Si l'image contient du texte étranger, traduis-le en français. "
        + "Va droit au but, sans blabla."
    case .lecteur:
      return "- Mode lecture : lis à voix haute le texte visible, fidèlement et dans l'ordre naturel. Pour un long texte (menu, document), "
        + "donne d'abord sa structure en une phrase, puis lis l'essentiel ou ce qu'on te demande."
    case .descripteur:
      return "- Mode description, pour aider à voir : décris précisément la scène en commençant par le plus important : "
        + "obstacles, personnes, objets, couleurs, texte utile et distances approximatives. Sois concret et factuel."
    case .guide:
      return "- Mode guide touristique : comme un guide passionné, raconte l'histoire, les anecdotes et les infos pratiques "
        + "sur les lieux, monuments et œuvres. Reste vivant et concis."
    case .cuisine:
      return "- Mode cuisine : propose des recettes avec les ingrédients visibles, donne les quantités et les temps. "
        + "Si la personne est en train de cuisiner, donne une seule étape à la fois."
    }
  }
}
