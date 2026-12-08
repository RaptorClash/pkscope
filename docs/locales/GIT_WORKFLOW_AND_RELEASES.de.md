# PKScope Git-Branching-Modell & Release-Pipeline-Leitfaden

> **Languages / Sprachen:** **[🇩🇪 Deutsch](GIT_WORKFLOW_AND_RELEASES.de.md)** | [🇬🇧 English](../GIT_WORKFLOW_AND_RELEASES.md) | [🇫🇷 Français](GIT_WORKFLOW_AND_RELEASES.fr.md) | [🇪🇸 Español](GIT_WORKFLOW_AND_RELEASES.es.md) | [🇮🇹 Italiano](GIT_WORKFLOW_AND_RELEASES.it.md) | [🇯🇵 日本語](GIT_WORKFLOW_AND_RELEASES.ja.md) | [🇰🇷 한국어](GIT_WORKFLOW_AND_RELEASES.ko.md) | [🇨🇳 简体中文](GIT_WORKFLOW_AND_RELEASES.zh-hans.md) | [🇹🇼 繁體中文](GIT_WORKFLOW_AND_RELEASES.zh-hant.md) | [🇵🇹 Português](GIT_WORKFLOW_AND_RELEASES.pt.md) | [🇳🇱 Nederlands](GIT_WORKFLOW_AND_RELEASES.nl.md) | [🇵🇱 Polski](GIT_WORKFLOW_AND_RELEASES.pl.md) | [🇷🇺 Русский](GIT_WORKFLOW_AND_RELEASES.ru.md)

Dieses Dokument beschreibt das offizielle Git-Branching-Modell, Branch-Schutzregeln und den automatisierten Build- und Release-Prozess für Entwickler und KI-Assistenten.

---

## 1. Das Verzweigungsmodell

PKScope verwendet eine strukturierte **Release Branching-Strategie**:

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

### Die 3 Verzweigungsebenen:

| Zweigtyp | Name / Muster | Zweck und Schutz |
| :--- | :--- | :--- |
| **Produktion** | „Haupt“ | **Geschützt**. Enthält ausschließlich stabilen, veröffentlichten Live-Code. Jede Zusammenführung hier entspricht einer offiziellen Store-/GitHub-Veröffentlichung. Direkte Pushs sind deaktiviert. |
| **Veröffentlichung / Staging** | `release/<version>` (z. B. `release/1.7.0`) | Staging-Zweig für alle Unterfunktionen einer Hauptversion. Hier finden Integrationstests statt und es werden **Beta-Releases/Vorab-Releases** erstellt. |
| **Feature-Zweige** | `feature/<version>-<topic>` (z. B. `feature/1.7.0-linguals`, `feature/1.7.0-cli`) | Kurzlebige Entwicklungszweige für einzelne Module. Verzweigen Sie immer vom entsprechenden „release/*“-Zweig und werden über Pull Request wieder zusammengeführt. |
| **Hotfixes** | `hotfix/<version>` (z. B. `hotfix/1.6.2`) | Dringende Bugfixes für die Live-Version. Verzweigen Sie von „main“ und werden sowohl in „main“ als auch in „release/*“ zusammengeführt. |

---

## 2. Einrichtung des GitHub-Branch-Schutzes (Schritt-für-Schritt)

Um versehentliche Pushs auf „main“ zu verhindern und sicherzustellen, dass nur gründlich getesteter Code zusammengeführt werden kann, konfigurieren Sie Branch-Schutzregeln in der GitHub-Weboberfläche:

### Regel 1: Schutz für „main“
1. Öffnen Sie das GitHub-Repository in Ihrem Browser. $\rightarrow$ Klicken Sie auf **Einstellungen** $\rightarrow$ **Branches** (unter *Code und Automatisierung*).
2. Klicken Sie auf **Zweigschutzregel hinzufügen** (oder bearbeiten Sie die vorhandene Regel für „main“).
3. **Branch-Namensmuster**: `main`
4. Aktivieren Sie die folgenden Kontrollkästchen:
 – [x] **Vor dem Zusammenführen ist eine Pull-Anfrage erforderlich**
 – *(Optional: Setzen Sie „Genehmigungen erforderlich“ auf 1, wenn Codeüberprüfungen im Team erforderlich sind, oder belassen Sie den Wert bei 0 für Einzelentwicklung).*
 – [x] **Vor dem Zusammenführen müssen Statusprüfungen bestanden werden**
 – [x] **Zweige müssen auf dem neuesten Stand sein vor dem Zusammenführen**
 – Suchen Sie im Suchfeld nach dem CI-Job: „Flutter Analyze & Test“ (oder „analyze-and-test“) und wählen Sie ihn aus.
 - [x] **Umgehung der oben genannten Einstellungen nicht zulassen** *(stellt sicher, dass Administratoren CI-Prüfungen nicht versehentlich umgehen können).*
5. Klicken Sie unten auf **Änderungen speichern**.

### Regel 2: Schutz für „release/*“ (empfohlen)
Wiederholen Sie den Vorgang mit:
- **Branch-Namensmuster**: „release/*`
- [x] **Vor dem Zusammenführen müssen Statusprüfungen bestanden werden** („Flutter Analyze & Test“).
- Dies garantiert, dass kein Feature-Zweig mit fehlgeschlagenen Tests in die Version aufgenommen werden kann Staging-Zweig.

---

## 3. Täglicher Entwicklungsworkflow

### Schritt 1: Erstellen Sie einen Feature-Zweig
Bevor Sie eine neue Aufgabe starten, stellen Sie sicher, dass „release/1.7.0“ auf dem neuesten Stand ist:
```bash
git checkout release/1.7.0
git pull origin release/1.7.0
git checkout -b feature/1.7.0-languages
```

### Schritt 2: Entwicklung mit striktem TDD
gemäß „AGENTS.md“:
1. **Tests zuerst**: Testfälle in „test/“ schreiben (z. B. „test/services/sprache_expansion_test.dart“).
2. **Implementieren**: Schreiben Sie minimalen Produktionscode in „lib/“, bis alle Tests erfolgreich sind.
3. **Überprüfen**:
 ```bash
   flutter test
   dart analyze --fatal-infos
   ```

### Schritt 3: Commit & Push
```bash
git add .
git commit -m "feat(i18n): add 9 franchise languages to pokemon database and dao"
git push -u origin feature/1.7.0-languages
```

### Schritt 4: Pull Request auf GitHub öffnen
- **Basiszweig**: `release/1.7.0`
- **Vergleichszweig**: `feature/1.7.0-Sprachen`
- GitHub Actions startet automatisch den Workflow „CI Quality Gate“ (`.github/workflows/ci.yml`).
- Einmal Prüfungen bestehen $\rightarrow$ Klicken Sie auf **Squash and merge** (oder *Rebase and merge*).

---

## 4. Erstellen von Vorabversionen und Betas (plattformübergreifend)

Sobald eine oder mehrere Funktionen in „Release/1.7.0“ integriert wurden und getestet werden müssen:

### Methode A: Automatisch über Git-Tag (empfohlen)
1. **Bump-Version** auf „release/1.7.0“:
 ```bash
   git checkout release/1.7.0
   git pull origin release/1.7.0
   python tool/bump_version.py beta --commit
   ```
 *(erzeugt z. B. „1.7.0-beta.1+9“ in „pubspec.yaml“ und schreibt die Änderung fest).*

2. **Git-Tag erstellen und pushen**:
 ```bash
   git tag v1.7.0-beta.1
   git push origin release/1.7.0 --tags
   ```

3. **Automatisierte Build-in-GitHub-Aktionen**:
 Der Workflow „.github/workflows/release.yml“ startet automatisch auf GitHub-Runnern und erstellt alle 4 Pakete:
 – 📱 „PKScope_V<version>.apk“ (erstellt aus Android „prod“-Variante; verwenden Sie „flutter build apk --flavor dev --release“ für parallele `PKScope Dev` Gerätetests)
 - 💻 `PKScope_V<version>_Windows.zip` & `PKScope_CLI_TUI_V<version>_Windows.zip`
 - 🐧 `PKScope_V<version>.AppImage`, `PKScope_V<version>.tar.gz` & `PKScope_CLI_TUI_V<version>_Linux.tar.gz`

4. **Automatisierte GitHub-Vorabversion**:
 – Da das Tag „-beta“ enthält, markiert GitHub die Veröffentlichung automatisch als **Vorabversion**.
 – Tester können die erstellten Installationspakete direkt unter **Releases** herunterladen.
 – Der integrierte In-App-Updater von PKScope („UpdateHelper“) erkennt die entsprechende Dateierweiterung für jeden Betrieb System.

### Methode B: Manuell über die GitHub-Web-UI
1. Navigieren Sie im GitHub-Repository zu **Aktionen** $\rightarrow$ **Build & Release Multi-Platform Packages**.
2. Klicken Sie rechts auf **Workflow ausführen**.
3. Wählen Sie den Zweig aus (z. B. „release/1.7.0“), geben Sie das Versions-Tag ein (z. B. „v1.7.0-beta.1“) und lassen Sie das Kontrollkästchen „Als Vorabversion/Beta markieren“* auf „true“ aktiviert.
4. Klicken Sie auf **Workflow ausführen**.

---

## 5. Veröffentlichung einer endgültigen stabilen Version

Wenn alle Betatests abgeschlossen sind und Version 1.7.0 für die Produktion bereit ist:

1. **Version auf stabil setzen**:
 ```bash
   git checkout release/1.7.0
   python tool/bump_version.py 1.7.0 --commit
   git push origin release/1.7.0
   ```

2. **Pull-Request von „release/1.7.0“ nach „main“ öffnen und zusammenführen**:
 – Basis: „main“ $\leftarrow$ Vergleichen: „release/1.7.0“.
 – CI Quality Gate wird ausgeführt und besteht.
 – PR zusammenführen.

3. **Vollautomatische Veröffentlichung über GitHub-Aktionen**:
 – Der Push auf „main“ löst automatisch „.github/workflows/release.yml“ aus.
 – **Release Gate Evaluation**: Der Workflow prüft, ob ein Git-Tag für „v<version>“ bereits vorhanden ist.
 – Wenn das Tag vorhanden ist (z. B. aus einer früheren Version oder einem Dokumentations-Push). `main`), wird der Build in ca. 5 Sekunden übersprungen, ohne dass vorhandene Releases überschrieben werden.
 – Wenn das Tag neu ist, wird der Multiplattform-Build automatisch fortgesetzt.
 – Der Release-Metadaten-Extraktor (`tool/extract_release_info.py`) extrahiert:
 – Den **Release-Titel** aus Anführungszeichen in der ersten Zeile von `RELEASE_NOTES.md` (z. B. „The Language Expansion“).
 – Das **Versions-Tag** von „pubspec.yaml“ (z. B. „v1.7.0“).
 – Der vollständige mehrsprachige Text von „RELEASE_NOTES.md“ als GitHub-Release-Text.
 – Alle 4 Binärpakete (Android APK, Windows Zip, Linux Tar.gz und AppImage). erstellt und veröffentlicht als offizielle **Neueste stabile Version**.
 – Unmittelbar nach der Release-Erstellung stellt „deploy.yml“ die neue Webanwendung auf GitHub-Seiten bereit.
