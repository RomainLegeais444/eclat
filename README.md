<p align="center">
  <img src="docs/icone.png" width="128" alt="Icône d'Éclat">
</p>

<h1 align="center">Éclat</h1>

<p align="center">
  Nettoie, range et protège ton Mac. Gratuit, open source, avec une IA qui tourne sur ta machine.
</p>

<p align="center">
  <img src="docs/demo-eclat.gif" width="800" alt="Démonstration d'Éclat">
</p>

<p align="center"><a href="docs/demo-eclat.mp4">Vidéo de présentation (22 s, MP4)</a> · <a href="README.en.md">English version</a></p>

*English summary: Éclat is a free, open-source macOS cleaner, disk analyzer and security checker written in SwiftUI, with an assistant powered by Apple's on-device model. The interface is in French. MIT licence.*

## Pourquoi

Les nettoyeurs pour Mac sont souvent payants, sur abonnement, et suppriment parfois plus qu'on ne le voudrait. Éclat fait le même travail de fond sans compte ni abonnement. Il te montre tout ce qu'il a trouvé, puis attend ta décision. L'assistant IA utilise le modèle d'Apple, qui tourne sur ton Mac : aucun fichier, aucun chemin, aucune donnée n'est envoyé en ligne.

## Fonctionnalités

| Écran | Ce qu'il fait |
|---|---|
| **Tableau de bord** | Analyse complète en un clic : espace, sécurité, gros fichiers, démarrage. Diagnostic de l'IA classé par gain. |
| **Assistant IA** | Répond à tes questions sur ton Mac à partir des résultats d'analyse. Un bouton ✨ sur chaque fichier explique ce que c'est et si on peut le supprimer. |
| **Nettoyage** | Caches des applis et des navigateurs, journaux, Xcode, caches npm, Homebrew, pip, Yarn, Gradle, Cargo, installeurs, sauvegardes iPhone, pièces jointes Mail, corbeille. |
| **Gros fichiers** | Les fichiers les plus lourds de ton dossier personnel, avec un seuil réglable. |
| **Explorateur d'espace** | Descente dossier par dossier, triée par taille. |
| **Doublons** | Fichiers identiques comparés par empreinte SHA-256. Un exemplaire est toujours gardé. |
| **Projets de dev** | `node_modules`, `.build`, `target`, `Pods`, environnements Python des projets non touchés depuis 30 jours. |
| **Applications** | Désinstallation avec tous les restes dans la Bibliothèque, et recherche des restes d'applis déjà supprimées. |
| **Démarrage** | Agents et services lancés automatiquement, avec leur éditeur vérifié par signature. |
| **Sécurité** | FileVault, pare-feu, Gatekeeper, SIP, verrouillage d'écran, ouverture automatique, compte invité, partages ouverts, mises à jour, XProtect, signature des applis installées. Score sur 100 et lien vers le bon réglage. |
| **Moniteur** | Processeur, mémoire, disque, batterie et programmes gourmands, en direct. Aussi dans la barre de menus. |
| **Maintenance** | Cache DNS, mémoire inactive, index Spotlight, menu « Ouvrir avec », aperçus du Finder, relance du Finder et du Dock. |
| **Journal** | Chaque suppression notée avec sa date, son chemin et sa taille. |

## Les règles de sécurité d'Éclat

1. Rien n'est supprimé sans une liste visible et ta confirmation.
2. Seul ce qui se régénère (caches, journaux, produits de build) est supprimé définitivement. Tout le reste part à la corbeille, donc reste récupérable.
3. Les catégories à risque (installeurs, sauvegardes iPhone, corbeille, restes orphelins) ne sont jamais cochées d'office.
4. Un garde-fou unique refuse toute suppression hors de ton dossier personnel, trop près de sa racine, ou hors d'une appli dans `/Applications`.
5. Pas de `sudo` : les tâches administrateur passent par la fenêtre de mot de passe de macOS.
6. L'IA conseille, elle ne supprime jamais rien.

## Configuration requise

1. macOS 26 ou plus récent, Mac avec puce Apple.
2. Apple Intelligence activé pour l'assistant IA. Sans lui, tout le reste fonctionne.
3. Accès complet au disque recommandé (Réglages Système, Confidentialité et sécurité). Sans lui, la corbeille, Safari, Mail et les sauvegardes iPhone restent invisibles. L'appli te l'indique et ouvre le bon réglage.

## Installation

### Télécharger

Prends `Eclat.app.zip` dans la page [Releases](../../releases), décompresse-le et glisse `Eclat.app` dans Applications.

L'appli n'est pas notariée par Apple, macOS la bloque donc au premier lancement. Pour l'autoriser, fais un clic droit sur l'appli puis « Ouvrir », ou lance cette commande :

```bash
xattr -dr com.apple.quarantine /Applications/Eclat.app
```

### Compiler depuis les sources

Il faut Xcode 26 ou ses outils en ligne de commande.

```bash
git clone https://github.com/RomainLegeais444/eclat.git
cd eclat
./build.sh
open Eclat.app
```

Tests :

```bash
swift test
```

## Organisation du code

| Fichier | Rôle |
|---|---|
| `Core.swift` | Commandes système, mesure des tailles, journal, garde-fou de suppression |
| `CleanEngine.swift`, `Scanners.swift` | Nettoyage, gros fichiers, explorateur, doublons, projets de dev |
| `AppsEngine.swift`, `SecurityEngine.swift`, `SystemStats.swift` | Applications, sécurité et démarrage, moniteur |
| `AIService.swift` | Assistant IA local (framework FoundationModels) |
| `ViewModels.swift` et les fichiers `*Views.swift` | Interface SwiftUI |

Aucune dépendance externe : seulement les frameworks d'Apple.

## Contribuer

Les signalements et les propositions sont les bienvenus dans les Issues. Une règle pour toute contribution : chaque suppression passe par `Remover.remove`, jamais par un appel direct.

## Avertissement

Éclat est fourni tel quel, sans garantie (voir la licence). Garde une sauvegarde Time Machine à jour, comme avec n'importe quel outil de nettoyage. Éclat est un projet indépendant, sans lien avec MacPaw ni CleanMyMac.

## Licence

[MIT](LICENSE), © 2026 Liberum Studio.
