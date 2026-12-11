# Claude Lunettes

Une appli iPhone qui met une IA dans tes Ray-Ban Meta. Tu poses ta question, l'IA regarde ce que tu vois avec la caméra des lunettes, et elle te répond dans les oreilles.

```
Toi : « C'est quoi ce plat sur la carte ? »
  → micro des lunettes → reconnaissance vocale (iPhone)
  → photo prise par les lunettes
  → Claude (clé API) ou Apple Intelligence (gratuit, sans clé)
  → réponse lue dans les haut-parleurs des lunettes
```

## Nouveautés de la version 2

- **Deux moteurs au choix** (Réglages › Intelligence) :
  - **Claude** : le plus intelligent, voit vraiment l'image, cherche sur le web. Il faut une clé API.
  - **Apple Intelligence** : **gratuit, sans clé, même sans internet**. Tourne sur l'iPhone (iPhone 15 Pro ou plus récent, iOS 26, Apple Intelligence activé). Moins fort, pas de web ; l'appli lui décrit le texte et les objets vus par la caméra.
  - Sans clé Claude, l'appli bascule toute seule sur Apple Intelligence.
  - À savoir : un abonnement claude.ai (Pro ou Max) ne donne pas accès à l'API, on ne peut donc pas l'utiliser ici.
- **Nouveau design** : orbe animée qui change de couleur (écoute, regarde, réfléchit, répond), conversation en bulles, commandes en bas de l'écran sous le pouce, vibrations.
- **Modes** : Assistant, Traducteur, Lis-moi, Décris, Guide touristique, Cuisine. Chacun a son **action rapide** (bouton caméra à gauche) : photo + question toute prête, sans parler.
- **Écrire au lieu de parler** (bouton clavier à droite), et des suggestions à toucher.
- **Historique** (horloge en haut à gauche) : recherche, vignette de ce que tu voyais, relire dans les lunettes, partager.
- **Voix réglable** : vitesse et choix de la voix, avec un bouton pour écouter.
- **Siri et raccourcis** : « Dis Siri, parler à Claude Lunettes », « Lis-moi ce que je vois avec Claude Lunettes », « Décris ce que je vois avec Claude Lunettes ».
- Appui long sur une réponse : copier, relire, partager.

Ça ne touche **pas** au logiciel des lunettes : Meta AI reste là. L'appli passe par le kit officiel de Meta pour les développeurs (Wearables Device Access Toolkit), en mode développeur.

---

## Ce qu'il te faut

- Ton iPhone (iOS 17.2 ou plus) avec l'appli **Meta AI** à jour, et tes Ray-Ban Meta à jour
- Ton **PC Windows** et le câble de l'iPhone
- Un compte **GitHub** (gratuit) : c'est lui qui fabrique l'appli sur un Mac dans le cloud
- Ton **identifiant Apple** habituel (le compte gratuit suffit)
- Au choix : un compte **API Anthropic** avec un peu de crédit (5 $ = des centaines de questions), **ou** un iPhone compatible Apple Intelligence (gratuit, sans clé)

Compte environ 45 minutes la première fois.

---

## Étape 1 — Mode développeur dans l'appli Meta AI

1. Ouvre **Meta AI** › **Réglages** › **Infos sur l'appli**.
2. Tape **5 fois** sur le numéro de version.
3. Active **Mode développeur**, puis confirme.

> Ce réglage peut se désactiver tout seul après une mise à jour des lunettes. Si un jour l'appli ne trouve plus tes lunettes, vérifie ici en premier.

## Étape 2 — Faire fabriquer l'appli par GitHub

1. Sur github.com, crée un dépôt **public** nommé `lunettes-claude` (un dépôt public = compilation gratuite et illimitée ; ta clé API n'est **jamais** dans le code).
2. Sur la page du dépôt vide, clique **uploading an existing file**.
3. Dézippe le dossier `LunettesClaude` sur ton PC, ouvre-le, sélectionne **tout son contenu** (y compris le dossier `.github`) et glisse-le dans la page. Clique **Commit changes**.
4. Va dans l'onglet **Actions**. Si GitHub demande d'activer les workflows, accepte. La compilation **« Fabriquer l'appli (.ipa) »** démarre (sinon : clique dessus › **Run workflow**).
5. Attends ~10-15 min la coche verte ✅. Ouvre l'exécution et télécharge **LunettesClaude-ipa** en bas de page. Dézippe-le : tu obtiens `LunettesClaude.ipa`.

> **Si c'est rouge ❌** : télécharge **journal-compilation** sur la même page et envoie-le à Claude, il corrige le code.
>
> **Si le dossier `.github` n'est pas passé** : dans le dépôt, **Add file › Create new file**, tape le nom `.github/workflows/build-ipa.yml` et colle le contenu du fichier.

## Étape 3 — Installer l'appli sur l'iPhone (Sideloadly)

1. Sur le PC, installe **iTunes depuis le site d'Apple** (pas la version Microsoft Store) puis **Sideloadly** (sideloadly.io).
2. Branche l'iPhone, déverrouille-le, accepte **Faire confiance à cet ordinateur**.
3. Ouvre Sideloadly, glisse `LunettesClaude.ipa`, mets ton identifiant Apple, coche le **rafraîchissement automatique** si proposé, puis **Start**. Ne change pas le *Bundle ID*.
4. Sur l'iPhone :
   - **Réglages › Général › VPN et gestion de l'appareil** › ton identifiant Apple › **Faire confiance**.
   - **Réglages › Confidentialité et sécurité › Mode développeur** › active-le (l'iPhone redémarre).

> **Limite du compte Apple gratuit** : l'appli doit être re-signée **tous les 7 jours**. Laisse le PC allumé avec Sideloadly sur le même Wi-Fi que l'iPhone pour qu'il le fasse tout seul, sinon refais **Start** (tes réglages et ta clé restent).

## Étape 4 — Choisir ton IA

**Option gratuite** : dans l'appli, roue crantée › Intelligence › **Apple (gratuit)**. Si le message dit que ce n'est pas prêt, active Apple Intelligence dans Réglages › Apple Intelligence et Siri, et laisse le modèle se télécharger.

**Option Claude (meilleure qualité)** :

1. Va sur **console.anthropic.com**, ajoute un peu de crédit (**Billing**).
2. Conseil : fixe une **limite de dépense mensuelle** au même endroit.
3. **API Keys › Create Key**, copie la clé (`sk-ant-…`).
4. Dans l'appli **Claude Lunettes** : roue crantée › colle la clé › **Enregistrer la clé**.

## Étape 5 — Premier lancement

Ouvre **Claude Lunettes** et suis la carte « Mise en route » :

1. **Connecter** → l'appli Meta AI s'ouvre, valide, tu reviens.
2. **Autoriser la caméra** → dans Meta AI, choisis **Toujours autoriser**.
3. **Autoriser** le micro et la reconnaissance vocale.
4. **Choisir** ton IA (Apple gratuit, ou clé Claude).

---

## Utilisation

- Mets tes lunettes, appuie sur le gros bouton. Tu entends **« Oui ? »** dans les lunettes.
- Pose ta question en regardant ce dont tu parles. L'appli prend une photo au moment où tu as fini de parler.
- **Mode conversation** (activé par défaut) : après la réponse, Claude t'écoute encore 6 secondes pour une question de suivi. Dis **« c'est tout »** pour arrêter, ou tais-toi.
- Touche le bouton pendant une réponse pour couper.

### Le lancer sans sortir le téléphone

D'abord, dans l'appli **Raccourcis**, crée un raccourci qui contient juste l'action **« Parler à Claude »** (cherche « Claude Lunettes »). Ensuite :

- **Bouton Action** (iPhone 15 Pro et plus) : Réglages › Bouton Action › Raccourci › choisis ce raccourci.
- **Toucher le dos** : Réglages › Accessibilité › Toucher › Toucher le dos › Double toucher › choisis ce raccourci.

### Réglages de l'appli

| Réglage | Par défaut | Ce que ça fait |
|---|---|---|
| Modèle | Sonnet 5.5 | Haiku 5.5 = plus rapide et moins cher, Opus 5.5 = le plus fort |
| Caméra des lunettes | Oui | Envoie ce que tu vois avec chaque question |
| Recherche web | Oui | Claude peut chercher l'actu, des horaires, des prix… |
| Mode conversation | Oui | Questions de suivi sans réappuyer |

### Combien ça coûte

Avec Sonnet 5.5 (2 $ par million de tokens en entrée, 10 $ en sortie), une question avec photo coûte **moins d'un centime**. Chaque recherche web ajoute **1 centime** (10 $ les 1 000 recherches). Haiku 5.5 est encore beaucoup moins cher.

---

## Bonus (expérimental) — « Hey Meta, lance Claude »

Le kit Meta permet de lancer une appli à la voix. Il faut la déclarer chez Meta :

1. Sur **wearables.developer.meta.com**, crée un compte, une organisation, puis un projet.
2. Dans la configuration iOS du projet, mets le Bundle ID **`com.wilshy.lunettesclaude`**.
3. Choisis le **nom de l'appli** : c'est le mot que tu diras (« Hey Meta, lance *Claude* »). Évite « AI » dans le nom.
4. Crée une **nouvelle version** du projet (c'est elle qui active le lancement vocal).
5. Si ça ne marche toujours pas, ajoute dans GitHub (**Settings › Secrets and variables › Actions › Variables**) : `META_APP_ID` et `CLIENT_TOKEN` (donnés par le Developer Center) et `TEAM_ID` (ton identifiant d'équipe Apple), puis relance la compilation et réinstalle.

Quand c'est bon, la pastille **« Hey Meta OK »** apparaît dans l'appli. Ce lancement vocal marche le mieux quand l'appli est déjà ouverte en arrière-plan ; avec le téléphone verrouillé, iOS peut bloquer le micro.

---

## Dépannage

| Problème | Solution |
|---|---|
| Compilation rouge sur GitHub | Envoie le fichier **journal-compilation** à Claude |
| L'appli se ferme dès l'ouverture | Mode développeur de l'iPhone pas activé, ou les 7 jours sont passés → refais **Start** dans Sideloadly |
| « Lunettes ? » en gris | Lunettes allumées et sur le nez ? Mode développeur Meta AI toujours activé ? |
| Pas de photo envoyée | Refais l'étape « Autoriser la caméra » (Toujours autoriser). Avec un compte Apple gratuit, la caméra passe par Bluetooth : l'image est plus petite, c'est normal |
| « Clé API refusée » | Recrée une clé sur console.anthropic.com et recolle-la |
| Le son sort du téléphone | Les lunettes ne sont pas connectées en Bluetooth à l'iPhone |

## Vie privée

Ta voix est transcrite par l'iPhone (reconnaissance vocale d'Apple). Le texte de ta question et la photo partent vers l'API d'Anthropic. Rien ne passe par un autre serveur. La clé API est rangée dans le trousseau chiffré de l'iPhone.

## Comment c'est fait

- `LunettesClaude/Glasses/GlassesManager.swift` : connexion aux lunettes, caméra, « Hey Meta » (kit Meta DAT 1.0.1)
- `LunettesClaude/Voice/` : micro des lunettes (Bluetooth HFP), reconnaissance vocale en français, lecture des réponses phrase par phrase
- `LunettesClaude/AI/ClaudeClient.swift` : appel à l'API Claude en streaming, avec la recherche web
- `LunettesClaude/AI/AppleAI.swift` : Apple Intelligence sur l'iPhone (gratuit) ; `ImageInsight.swift` : lecture du texte et des objets sur la photo
- `LunettesClaude/App/Assistant.swift` : enchaîne écoute → photo → IA → réponse ; `Persona.swift` : les modes ; `HistoryStore.swift` : l'historique
- `LunettesClaude/Views/` : écran principal, réglages, historique
- `project.yml` + `.github/workflows/build-ipa.yml` : génération du projet Xcode et compilation sur GitHub
