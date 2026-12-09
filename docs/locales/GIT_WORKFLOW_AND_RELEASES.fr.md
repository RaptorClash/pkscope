# Guide du modèle de branchement Git et du pipeline de versions PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](GIT_WORKFLOW_AND_RELEASES.de.md) | [🇬🇧 English](../GIT_WORKFLOW_AND_RELEASES.md) | **[🇫🇷 Français](GIT_WORKFLOW_AND_RELEASES.fr.md)** | [🇪🇸 Español](GIT_WORKFLOW_AND_RELEASES.es.md) | [🇮🇹 Italiano](GIT_WORKFLOW_AND_RELEASES.it.md) | [🇯🇵 日本語](GIT_WORKFLOW_AND_RELEASES.ja.md) | [🇰🇷 한국어](GIT_WORKFLOW_AND_RELEASES.ko.md) | [🇨🇳 简体中文](GIT_WORKFLOW_AND_RELEASES.zh-hans.md) | [🇹🇼 繁體中文](GIT_WORKFLOW_AND_RELEASES.zh-hant.md) | [🇵🇹 Português](GIT_WORKFLOW_AND_RELEASES.pt.md) | [🇳🇱 Nederlands](GIT_WORKFLOW_AND_RELEASES.nl.md) | [🇵🇱 Polski](GIT_WORKFLOW_AND_RELEASES.pl.md) | [🇷🇺 Русский](GIT_WORKFLOW_AND_RELEASES.ru.md)

Ce document décrit le modèle officiel de branchement Git, les règles de protection des branches et le processus automatisé de construction et de déploiement pour les développeurs et les assistants IA.

---

## 1. Le modèle de branchement

PKScope utilise une **stratégie de branchement de version** structurée :

```mermaid
gitGraph
    commit id: "v1.6.1 (Production)" tag: "v1.6.1"
    branch "release/1.7.0"
    checkout "release/1.7.0"
    commit id: "Init 1.7.0 Development"
    
    branch "feature/1.7.0-languages"
    checkout "feature/1.7.0-languages"
    commit id: "TDD: Languages in SQLite"
    checkout "release/1.7.0"
    merge "feature/1.7.0-languages" id: "PR #1 in release/1.7.0"
    
    commit id: "Bump Beta 1" tag: "v1.7.0-beta.1"
    
    branch "feature/1.7.0-cli"
    checkout "feature/1.7.0-cli"
    commit id: "TDD: Local REST & CLI"
    checkout "release/1.7.0"
    merge "feature/1.7.0-cli" id: "PR #2 in release/1.7.0"
    
    commit id: "Bump Beta 2" tag: "v1.7.0-beta.2"
    
    checkout "main"
    merge "release/1.7.0" id: "Final Release PR" tag: "v1.7.0"
```

### Les 3 niveaux de branches :

| Type de succursale | Nom / Modèle | Objectif et protection |
| :--- | :--- | :--- |
| **Production** | `main` | **Protégé**. Contient du code live exclusivement stable et publié. Chaque fusion ici correspond à une version officielle de la boutique / GitHub. Les poussées directes sont désactivées. |
| **Sortie / Mise en scène** | `release/<version>` (par exemple `release/1.7.0`) | Branche intermédiaire pour toutes les sous-fonctionnalités d’une version majeure. C'est ici que les tests d'intégration ont lieu et que les **versions bêta/préversions** sont créées. |
| **Branches de fonctionnalités** | `feature/<version>-<topic>` (par exemple `feature/1.7.0-languages`, `feature/1.7.0-cli`) | Branches de développement de courte durée pour des modules individuels. Branchez toujours la branche `release/*` correspondante et sont fusionnés via Pull Request. |
| **Correctifs** | `hotfix/<version>` (par exemple `hotfix/1.6.2`) | Corrections de bugs urgents pour la version live. Bifurquez de `main` et fusionnez en `main` et `release/*`. |

---

## 2. Configuration de la protection des branches GitHub (Étape par étape)

Pour éviter les transmissions accidentelles vers `main` et garantir que seul le code minutieusement testé peut être fusionné, configurez les règles de protection des branches dans l'interface Web GitHub :

### Règle 1 : Protection pour `main`
1. Ouvrez le référentiel GitHub dans votre navigateur $\rightarrow$ Cliquez sur **Paramètres** $\rightarrow$ **Branches** (sous *Code et automatisation*).
2. Cliquez sur **Ajouter une règle de protection de branche** (ou modifiez la règle existante pour `main`).
3. **Modèle de nom de succursale** : `main`
4. Cochez les cases suivantes :
 - [x] **Exiger une pull request avant la fusion**
 - *(Facultatif : définissez "Exiger des approbations" sur 1 si des révisions de code d'équipe sont requises, ou gardez-le à 0 pour le développement en solo).*
 - [x] **Exiger que les vérifications de statut soient réussies avant la fusion**
 - [x] **Exiger que les branches soient à jour avant la fusion fusion**
 - Recherchez dans la zone de recherche le travail CI : `Flutter Analyze & Test` (ou `analyze-and-test`) et sélectionnez-le.
 - [x] **Ne pas autoriser le contournement des paramètres ci-dessus** *(garantit que les administrateurs ne peuvent pas contourner accidentellement les contrôles CI).*
5. Cliquez sur **Enregistrer les modifications** en bas.

### Règle 2 : Protection pour `release/*` (Recommandé)
Répétez le processus avec :
- **Modèle de nom de branche** : `release/*`
- [x] **Exiger que les vérifications de statut soient réussies avant la fusion** (`Flutter Analyze & Test`).
- Cela garantit qu'aucun La branche de fonctionnalités dont les tests ont échoué peut entrer dans la branche de préparation de la version.

---

## 3. Flux de travail de développement quotidien

### Étape 1 : Créer une branche de fonctionnalité
Avant de démarrer une nouvelle tâche, assurez-vous que `release/1.7.0` est à jour :
```bash
git checkout release/1.7.0
git pull origin release/1.7.0
git checkout -b feature/1.7.0-languages
```

### Étape 2 : Développement avec Strict TDD
Selon `AGENTS.md`:
1. **Tests d'abord** : écrivez les cas de test dans `test/` (par exemple `test/services/language_expansion_test.dart`).
2. **Mise en œuvre** : écrivez le code de production minimal dans `lib/` jusqu'à ce que tous les tests réussissent.
3. **Vérifiez** :
 ```bash
   flutter test
   dart analyze --fatal-infos
   ```

### Étape 3 : Valider et Pousser
```bash
git add .
git commit -m "feat(i18n): add 9 franchise languages to pokemon database and dao"
git push -u origin feature/1.7.0-languages
```

### Étape 4 : Ouvrir la demande d'extraction sur GitHub
- **Branche de base** : `release/1.7.0`
- **Branche de comparaison** : `feature/1.7.0-languages`
- GitHub Actions démarre automatiquement le flux de travail `CI Quality Gate` (`.github/workflows/ci.yml`).
- Une fois les vérifications réussies, $\rightarrow$ Cliquez sur **Écraser et fusionner** (ou *Rebase et fusionner*).

---

## 4. Création de pré-versions et de bêta (multi-plateforme)

Une fois qu'une ou plusieurs fonctionnalités ont été intégrées dans `release/1.7.0` et doivent être testées :

### Méthode A : automatiquement via Git Tag (recommandé)
1. **Version de bosse** sur `release/1.7.0` :
 ```bash
   git checkout release/1.7.0
   git pull origin release/1.7.0
   python tool/bump_version.py beta --commit
   ```
 *(par exemple, produit `1.7.0-beta.1+9` dans `pubspec.yaml` et valide la modification).*

2. **Créer et pousser un tag Git** :
   ```bash
   git tag v1.7.0-beta.1
   git push origin release/1.7.0 --tags
   ```

3. **Actions de construction automatisées dans GitHub** :
 Le workflow `.github/workflows/release.yml` démarre automatiquement sur les exécuteurs GitHub et construit les 4 packages :
 - 📱 `PKScope_V<version>.apk` (construit à partir de la version Android `prod` ; utilisez `flutter build apk --flavor dev --release` pour le parallèle `PKScope Dev` test de l'appareil)
 - 💻 `PKScope_V<version>_Windows.zip` & `PKScope_CLI_TUI_V<version>_Windows.zip`
 - 🐧 `PKScope_V<version>.AppImage`, `PKScope_V<version>.tar.gz` & `PKScope_CLI_TUI_V<version>_Linux.tar.gz`

4. **Pré-version automatisée de GitHub** :
 - Étant donné que la balise contient `-beta`, GitHub marque automatiquement la version comme **Pré-version**.
 - Les testeurs peuvent télécharger les packages d'installation intégrés directement sous **Releases**.
 - Le programme de mise à jour intégré à l'application de PKScope (`UpdateHelper`) détecte l'extension de fichier appropriée pour chaque système d'exploitation.

### Méthode B : manuellement via l'interface utilisateur Web GitHub
1. Dans le référentiel GitHub, accédez à **Actions** $\rightarrow$ **Build & Release Multi-Platform Packages**.
2. Cliquez sur **Exécuter le workflow** à droite.
3. Sélectionnez la branche (par exemple `release/1.7.0`), entrez la balise de version (par exemple `v1.7.0-beta.1`) et laissez la case *"Marquer comme pré-version / bêta"* cochée comme `true`.
4. Cliquez sur **Exécuter le workflow**.

---

## 5. Publication d'une version stable finale

Lorsque tous les tests bêta sont terminés et que la version 1.7.0 est prête pour la production :

1. **Définir la version sur stable** :
   ```bash
   git checkout release/1.7.0
   python tool/bump_version.py 1.7.0 --commit
   git push origin release/1.7.0
   ```

2. **Ouvrir la demande d'extraction de `release/1.7.0` à `main` et fusionner** :
 - Base : `main` $\leftarrow$ Comparez : `release/1.7.0`.
 - CI Quality Gate s'exécute et passe.
 - Fusionnez le PR.

3. **Publication entièrement automatisée via les actions GitHub** :
 - La poussée vers `main` déclenche automatiquement `.github/workflows/release.yml`.
 - **Évaluation de la porte de sortie** : le workflow vérifie si une balise git pour `v<version>` existe déjà.
 - Si la balise existe (par exemple à partir d'un version antérieure ou une documentation poussée sur `main`), la construction est ignorée en environ 5 secondes sans écraser les versions existantes.
 - Si la balise est nouvelle, la construction multiplateforme se déroule automatiquement.
 - L'extracteur de métadonnées de version (`tool/extract_release_info.py`) extrait :
 - Le **Titre de la version** à partir des guillemets sur la première ligne de `RELEASE_NOTES.md` (par exemple `The Language Expansion`).
 - La **balise de version** de `pubspec.yaml` (par exemple `v1.7.0`).
 - Le texte multilingue complet de `RELEASE_NOTES.md` en tant que corps de la version GitHub.
 - Les 4 packages binaires (Android APK, Windows Zip, Linux Tar.gz et AppImage) sont construits et publiés en tant que **Dernière version stable** officielle**.
 - Immédiatement après la création de la version, `deploy.yml` déploie la nouvelle application Web sur les pages GitHub.
