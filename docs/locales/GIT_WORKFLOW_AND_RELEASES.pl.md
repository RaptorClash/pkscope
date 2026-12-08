# PKScope Git Przewodnik po modelu rozgałęziania i wydawaniu potoków

> **Languages / Sprachen:** [🇩🇪 Deutsch](GIT_WORKFLOW_AND_RELEASES.de.md) | [🇬🇧 English](../GIT_WORKFLOW_AND_RELEASES.md) | [🇫🇷 Français](GIT_WORKFLOW_AND_RELEASES.fr.md) | [🇪🇸 Español](GIT_WORKFLOW_AND_RELEASES.es.md) | [🇮🇹 Italiano](GIT_WORKFLOW_AND_RELEASES.it.md) | [🇯🇵 日本語](GIT_WORKFLOW_AND_RELEASES.ja.md) | [🇰🇷 한국어](GIT_WORKFLOW_AND_RELEASES.ko.md) | [🇨🇳 简体中文](GIT_WORKFLOW_AND_RELEASES.zh-hans.md) | [🇹🇼 繁體中文](GIT_WORKFLOW_AND_RELEASES.zh-hant.md) | [🇵🇹 Português](GIT_WORKFLOW_AND_RELEASES.pt.md) | [🇳🇱 Nederlands](GIT_WORKFLOW_AND_RELEASES.nl.md) | **[🇵🇱 Polski](GIT_WORKFLOW_AND_RELEASES.pl.md)** | [🇷🇺 Русский](GIT_WORKFLOW_AND_RELEASES.ru.md)

Ten dokument opisuje oficjalny model rozgałęzień Git, zasady ochrony rozgałęzień oraz zautomatyzowany proces kompilacji i wydawania dla programistów i asystentów AI.

---

## 1. Model rozgałęziający

PKScope wykorzystuje ustrukturyzowaną **Strategię rozgałęziania wydań**:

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

### 3 poziomy oddziałów:

| Typ oddziału | Nazwa / Wzór | Cel i ochrona |
| :--- | :--- | :--- |
| **Produkcja** | `main` | **Chroniony**. Zawiera wyłącznie stabilny, opublikowany kod na żywo. Każde połączenie tutaj odpowiada oficjalnemu wydaniu sklepu/GitHub. Bezpośrednie wypchnięcia są wyłączone. |
| **Wydanie / Inscenizacja** | `release/<version>` (np. `release/1.7.0`) | Gałąź testowa dla wszystkich funkcji podrzędnych wersji głównej. To tutaj przeprowadzane są testy integracyjne i tworzone są **Wersje beta/Wersje wstępne**. |
| **Oddziały fabularne** | `feature/<version>-<topic>` (np. `feature/1.7.0-languages`, `feature/1.7.0-cli`) | Krótkotrwałe gałęzie rozwojowe dla poszczególnych modułów. Zawsze rozgałęziaj odpowiednią gałąź `release/*` i łącz z powrotem za pomocą żądania ściągnięcia. |
| **Poprawki** | `hotfix/<version>` (np. `hotfix/1.6.2`) | Pilne poprawki błędów wersji live. Odgałęziamy `main` i łączymy je w `main` i `release/*`. |

---

## 2. Konfiguracja ochrony oddziału GitHub (krok po kroku)

Aby zapobiec przypadkowym wypchnięciom do `main` i mieć pewność, że można scalić tylko dokładnie przetestowany kod, skonfiguruj reguły ochrony gałęzi w interfejsie internetowym GitHub:

### Zasada 1: Ochrona dla `main`
1. Otwórz repozytorium GitHub w swojej przeglądarce $\rightarrow$ Kliknij **Ustawienia** $\rightarrow$ **Oddziały** (pod *Kod i automatyzacja*).
2. Kliknij **Dodaj regułę ochrony oddziału** (lub edytuj istniejącą regułę dla `main`).
3. **Wzorzec nazwy oddziału**: `main`
4. Zaznacz następujące pola wyboru:
 - [x] **Wymagaj żądania ściągnięcia przed połączeniem**
 - *(Opcjonalnie: ustaw opcję „Wymagaj zatwierdzeń” na 1, jeśli wymagane są przeglądy kodu zespołowego, lub pozostaw wartość 0 w przypadku programowania solo).*
 - [x] **Wymagaj sprawdzenia stanu przed połączeniem**
 - [x] **Wymagaj, aby gałęzie były aktualne przed połączeniem**
 - Wyszukaj w polu wyszukiwania zadanie CI: `Flutter Analyze & Test` (lub `analyze-and-test`) i wybierz je.
 - [x] **Nie zezwalaj na omijanie powyższych ustawień** *(zapewnia, że administratorzy nie będą mogli przypadkowo ominąć kontroli CI).*
5. Kliknij **Zapisz zmiany** na dole.

### Zasada 2: Ochrona dla `release/*` (zalecane)
Powtórz proces z:
- **Wzorzec nazwy oddziału**: `release/*`
- [x] **Wymagaj pozytywnego sprawdzenia stanu przed połączeniem** (`Flutter Analyze & Test`).
 — gwarantuje to, że żadna gałąź funkcji z nieudanymi testami nie będzie mogła wejść do gałęzi tymczasowej wydania.

---

## 3. Codzienny przebieg prac rozwojowych

### Krok 1: Utwórz gałąź funkcji
Przed rozpoczęciem nowego zadania upewnij się, że `release/1.7.0` jest aktualny:
```bash
git checkout release/1.7.0
git pull origin release/1.7.0
git checkout -b feature/1.7.0-languages
```

### Krok 2: Rozwój ze ścisłym TDD
Zgodnie z `AGENTS.md`:
1. **Najpierw testy**: Zapisz przypadki testowe w `test/` (np. `test/services/language_expansion_test.dart`).
2. **Zaimplementuj**: Napisz minimalny kod produkcyjny w `lib/`, aż wszystkie testy zakończą się sukcesem.
3. **Sprawdź**:
 ```bash
   flutter test
   dart analyze --fatal-infos
   ```

### Krok 3: Zatwierdź i wypchnij
```bash
git add .
git commit -m "feat(i18n): add 9 franchise languages to pokemon database and dao"
git push -u origin feature/1.7.0-languages
```

### Krok 4: Otwórz żądanie ściągnięcia na GitHub
- **Oddział podstawowy**: `release/1.7.0`
- **Porównaj oddział**: `feature/1.7.0-languages`
- Akcje GitHub automatycznie rozpoczynają przepływ pracy `CI Quality Gate` (`.github/workflows/ci.yml`).
- Po pomyślnym zakończeniu kontroli $\rightarrow$ Kliknij **Zmiażdż i scal** (lub *Zmień bazę i scal*).

---

## 4. Tworzenie wersji przedpremierowych i wersji beta (wieloplatformowe)

Gdy jedna lub więcej funkcji zostanie zintegrowana z `release/1.7.0` i wymaga testowania:

### Metoda A: automatycznie za pomocą tagu Git (zalecane)
1. **Wersja podstawowa** w `release/1.7.0`:
 ```bash
   git checkout release/1.7.0
   git pull origin release/1.7.0
   python tool/bump_version.py beta --commit
   ```
 *(np. tworzy `1.7.0-beta.1+9` w `pubspec.yaml` i zatwierdza zmianę).*

2. **Utwórz i wypchnij tag Git**:
 ```bash
   git tag v1.7.0-beta.1
   git push origin release/1.7.0 --tags
   ```

3. **Automatyczne akcje kompilacji w GitHub**:
 Przepływ pracy `.github/workflows/release.yml` rozpoczyna się automatycznie w modułach uruchamiających GitHub i kompiluje wszystkie 4 pakiety:
 - 📱 `PKScope_V<version>.apk` (zbudowany z wersji Androida `prod`; użyj `flutter build apk --flavor dev --release` dla wersji równoległej `PKScope Dev` testowanie urządzenia)
 - 💻 `PKScope_V<version>_Windows.zip` & `PKScope_CLI_TUI_V<version>_Windows.zip`
 - 🐧 `PKScope_V<version>.AppImage`, `PKScope_V<version>.tar.gz` i `PKScope_CLI_TUI_V<version>_Linux.tar.gz`

4. **Automatyczna wersja wstępna GitHub**:
 - Ponieważ tag zawiera `-beta`, GitHub automatycznie oznacza wersję jako **Wersję wstępną**.
 - Testerzy mogą pobrać zbudowane pakiety instalacyjne bezpośrednio w **Wersje**.
 - Zintegrowany aktualizator aplikacji PKScope (`UpdateHelper`) wykrywa odpowiednie rozszerzenie pliku dla każdego systemu operacyjnego.

### Metoda B: ręcznie za pomocą interfejsu internetowego GitHub
1. W repozytorium GitHub przejdź do **Actions** $\rightarrow$ **Twórz i wydawaj pakiety wieloplatformowe**.
2. Kliknij **Uruchom przepływ pracy** po prawej stronie.
3. Wybierz gałąź (np. `release/1.7.0`), wprowadź znacznik wersji (np. `v1.7.0-beta.1`) i pozostaw pole wyboru *„Oznacz jako wersję wstępną / wersję beta”* zaznaczone jako `true`.
4. Kliknij **Uruchom przepływ pracy**.

---

## 5. Publikacja ostatecznej wersji stabilnej

Kiedy wszystkie testy beta zostaną zakończone i wersja 1.7.0 będzie gotowa do produkcji:

1. **Ustaw wersję na stabilną**:
 ```bash
   git checkout release/1.7.0
   python tool/bump_version.py 1.7.0 --commit
   git push origin release/1.7.0
   ```

2. **Otwórz żądanie ściągnięcia z `release/1.7.0` do `main` i scal**:
 - Podstawa: `main` $\leftarrow$ Porównaj: `release/1.7.0`.
 - Brama jakości CI działa i przechodzi.
 - Scal PR.

3. **W pełni zautomatyzowane udostępnianie za pośrednictwem akcji GitHub**:
 — Push do `main` automatycznie uruchamia `.github/workflows/release.yml`.
 — **Ocena bramki wydania**: Przepływ pracy sprawdza, czy tag git dla `v<version>` już istnieje.
 — Jeśli tag istnieje (np. z wcześniejszej wersji lub przesłania dokumentacji na `main`), kompilacja zostanie pominięta w ciągu ~5 sekund bez nadpisywania istniejących wersji.
 - Jeśli tag jest nowy, kompilacja wieloplatformowa przebiega automatycznie.
 - Ekstraktor metadanych wersji (`tool/extract_release_info.py`) wyodrębnia:
 - **Tytuł wydania** z cudzysłowu pierwszego wiersza `RELEASE_NOTES.md` (np. `The Language Expansion`).
 - **Znacznik wersji** z `pubspec.yaml` (np. `v1.7.0`).
 - Pełny tekst wielojęzyczny z `RELEASE_NOTES.md` jako Treść wydania GitHub.
 — Wszystkie 4 pakiety binarne (Android APK, Windows Zip, Linux Tar.gz i AppImage) zostały zbudowane i opublikowane jako oficjalne **Najnowsze wydanie stabilne**.
 — Natychmiast po utworzeniu wydania `deploy.yml` wdraża nową aplikację internetową na stronach GitHub.
