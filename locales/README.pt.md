> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | **[🇵🇹 Português](README.pt.md)** | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

<div align="center">

<img src="assets/app_icon.png" width="96" alt="Logotipo do PKScope" />

# PKScope

**Pokédex, Living Dex e rastreador de Shiny Hunt offline-first** *(anteriormente PokéVault)*<br />
Construído com Flutter & Dart para **Android, Windows, Linux e Web** — além de um **CLI** e **UI de Terminal** nativos.

<p>
  <a href="https://raptorclash.github.io/pkscope/"><strong>🌐 Experimente o App Web ao Vivo</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/releases/latest"><strong>⬇️ Baixar Última Versão</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RaptorClash/pkscope/discussions"><strong>💬 Discussões da Comunidade</strong></a>
</p>

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/RaptorClash/pkscope?color=7c3aed)](https://github.com/RaptorClash/pkscope/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/RaptorClash/pkscope/total?color=6366f1)](https://github.com/RaptorClash/pkscope/releases)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

<br />

<img src="docs/demo_showcase.gif" width="800" alt="Demonstração de Funcionalidades do PKScope" />

</div>

## ⚡ Por que PKScope?

| Capacidade | PKScope | Rastreadores Web Típicos |
| :--- | :---: | :---: |
| **100% Offline-First (SQLite)** | ✅ Funciona em qualquer lugar sem internet | ❌ Requer navegador/servidor |
| **Sem Anúncios, Paywalls ou Conta Obrigatória** | ✅ Código aberto (GPL-3.0) | ⚠️ Frequentemente com anúncios ou restrições |
| **OCR Ao Vivo & Rastreamento via Emulador Lua** | ✅ Câmera de Desktop, Mobile & scripts Lua | ❌ Apenas cliques manuais |
| **Caixa de PC de 30 Slots & Tipos Históricos** | ✅ Precisão por região/form/gen | ⚠️ Checklists básicos |
| **Caçadas Brilhantes, Probabilidades & Bolas Correspondentes** | ✅ Contadores internos, fases & guias | ⚠️ Ferramentas separadas necessárias |
| **CLI Nativo & Interface de Terminal** | ✅ CLI `pkscope` & `pkscope-tui` | ❌ Não disponível |
| **13 Idiomas na UI + 9 Idiomas de Espécies** | ✅ Seleção de idioma independente | ⚠️ Geralmente apenas inglês |
| **Sincronização Opcional na Nuvem** | ✅ Mesclagem de patch direta no Google Drive | ⚠️ Servidores travados do fornecedor |

## 📥 Baixar e Instalar (Para Usuários)

Baixe os binários pré-compilados mais recentes em **[GitHub Releases](https://github.com/RaptorClash/pkscope/releases/latest)** — nenhuma compilação é necessária:

| Plataforma | Download | Observações |
| :--- | :--- | :--- |
| **🌐 Web App** | **[raptorclash.github.io/pkscope](https://raptorclash.github.io/pkscope/)** | Acesso instantâneo no seu navegador, sem necessidade de instalação |
| **🤖 Android** | [`PKScope_*.apk`](https://github.com/RaptorClash/pkscope/releases/latest) | Baixe e instale o APK diretamente no Android |
| **🪟 Windows** | [`PKScope_*_Windows.zip`](https://github.com/RaptorClash/pkscope/releases/latest) | Extraia e execute `pkscope.exe` |
| **🐧 Linux** | [`PKScope_*.AppImage`](https://github.com/RaptorClash/pkscope/releases/latest) / `.tar.gz` | Torne o AppImage executável (`chmod +x`) e inicie |
| **⌨️ CLI & TUI** | [`PKScope_CLI_TUI_*`](https://github.com/RaptorClash/pkscope/releases/latest) | Bundles standalone para Windows `.zip` e Linux `.tar.gz` |

## ✨ Recursos

* **Pokédex & Living Dex Management:** Multi-Dex organization inside nested folders for individual games, regions, generations, or custom challenges.
* **Form & Historical Type Tracking:** Support for regional variants, Mega Evolutions, Gigantamax, gender differences, and special forms (Unown, Vivillon, Alcremie, etc.), including generation-accurate historical types in older regional Dexes.
* **PC Box & List Views:** Interactive 30-slot PC Box grid and searchable List View with drag-and-drop custom box editing and batch selection.
* **Shiny Hunts & Method Guides:** Multi-hunt dashboard with encounter counters, real-time odds calculation, phase logging, AFK-aware timers, generation/edition-filtered methods, and step-by-step hunting guides.
* **Calculators & Share Cards:** Cross-generation catch rate calculator (including *Legends: Arceus* and *Legends: Z-A*), multi-step Shiny breeding chains with Ditto/Baby paths, legal Poké Ball recommendations, and high-resolution Dex Completion Share Cards.
* **Live Game Tracking (OCR & Emulator Lua):** Automatic encounter and catch detection via Desktop Window OCR, the Mobile Camera OCR scanner (fullscreen, split-screen, and PiP), and emulator Lua scripts.
* **CLI, Terminal UI & Local Live-API:** Full terminal automation via `pkscope` (`--json`, REPL `shell`, XLSX workbook export) and `pkscope-tui` (4 visual styles, mouse support, optional pixel sprites, and 13 languages), connected either live over an authenticated REST/WebSocket API or directly to SQLite WAL when offline.
* **Offline-First Storage & Cloud Sync:** Local storage in `pokedex.sqlite` and `user_data.sqlite` with incremental OTA database updates, full SQLite/JSON/selective Dex backup & recovery, and optional Google Drive sync using field-level patch merging.
* **13 UI Languages & Custom Themes:** Complete localization in 13 UI languages, an independent Pokémon species language selector across 9 official franchise languages, and customizable Light/Dark color themes.

## 📸 Capturas de tela

<!-- PKSCOPE:SCREENSHOTS:START -->

| Pastas Principais & Aninhadas | Visualização de Caixa de PC (30 Slots) |
| :---: | :---: |
| __BLOCO_DE_EMBLEMA_7__ | __BLOCO_DE_EMBLEMA_8__ |

| Detalhes do Pokémon & Bolas Correspondentes | Rastreador de Caça Brilhante |
| :---: | :---: |
| __BLOCO_DE_DISTINTIVO_9__ | __BLOCO_DE_DISTINTIVO_10__ |

| Rastreador OCR para Desktop (Windows / Linux) | Scanner OCR de Câmera para Celular (Android) |
| :---: | :---: |
| ![Desktop OCR Tracker (Windows / Linux)](../docs/screenshots/en/ocr_desktop.webp) | ![Mobile Camera OCR Scanner (Android)](../docs/screenshots/en/ocr_scanner.webp) |

<details>
<summary>Mais visualizações (edição de caixa, gerenciamento de caixa, visualização de lista, criação de Dex, nova caça brilhante, caça múltipla, UI de terminal, configurações)</summary>

| Edição de Caixa & Seleção em Lote | Gestão de Caixa & Tamanho da Grade |
| :---: | :---: |
| __BLOCO_DE_DISTINTIVO_13__ | __BLOCO_DE_DISTINTIVO_14__ |

| Visualização em Lista | Criação de Dex e Filtros |
| :---: | :---: |
| __BLOCO_DE_DISTINTIVO_15__ | __BLOCO_DE_DISTINTIVO_16__ |

| Iniciar Nova Caçada de Shiny | Painel de Multi-Caçadas |
| :---: | :---: |
| __BLOCO_DE_DISTINTIVO_17__ | __BLOCO_DE_DISTINTIVO_18__ |

| Interface de Terminal (pkscope-tui) | Configurações & Sincronização |
| :---: | :---: |
| __BLOCO_DE_DISTINTIVO_19__ | __BLOCO_DE_DISTINTIVO_20__ |

</detalhes>

<!-- PKSCOPE:SCREENSHOTS:END -->

> As capturas de tela podem ser regeneradas em todos os 13 idiomas usando `python tool/generate_screenshots.py`.

## 🚀 Começando (Para Desenvolvedores)

### Pré-requisitos
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canal estável)
* Dart SDK (empacotado com Flutter)
* Python 3.10+ (para geração de banco de dados, tradução e scripts de captura de tela)

### Configuração
1. Clone do repositório:
   ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Instalação de dependências:
   ```bash
   flutter pub get
   ```
3. *(Opcional)* Reconstrução do banco de dados de referência `assets/db/pokedex.sqlite` incluído (`--skip-download` reutiliza dumps web locais existentes):
   ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Inicialização do aplicativo:
   ```bash
   flutter run
   ```

## 🛠️ Construindo o aplicativo

**Android (APK — Produção e desenvolvimento lado a lado):**
```bash
flutter build apk --flavor prod --release   # Package: com.raptorclash.pkscope
flutter build apk --flavor dev --release    # Package: com.raptorclash.pkscope.dev (PKScope Dev)
```

**Windows/Linux/Web:**
```bash
flutter build windows --release
flutter build linux --release
flutter build web --release
```

**Imagem do aplicativo Linux:**
```bash
appimage-builder --recipe AppImageBuilder.yml
```

**Binários CLI e TUI:**
```bash
dart build cli -t packages/pkscope_cli/bin/pkscope.dart -o build/cli_out
dart build cli -t packages/pkscope_tui/bin/pkscope_tui.dart -o build/tui_out
```

## 📚 Architecture & Documentation
* [Architecture Guide (`ARCHITECTURE.md`)](ARCHITECTURE.pt.md): State management (Provider), SQLite persistence & migrations, Google Drive patch-merge sync, and quality gates.
* [CLI, TUI & Local Live-API Guide (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): Security model, CLI commands (`pkscope`), TUI navigation & styles (`pkscope-tui`), and REST/WebSocket endpoints.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Connecting mGBA / BizHawk / DeSmuME scripts to PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.pt.md): 3-branch flow (`main`, `release/*`, `feature/*`), CI checks, and multi-platform release artifacts.
* [Database Generator Pipeline (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.pt.md): Offline PokéAPI parsing, scrapers, indexes, and SQLite validation.
* [Developer & Release Tools (`tool/README.md`)](../tool/locales/README.pt.md): Version bumping (`bump_version.py`), translation sync (`translate_all.py`), and screenshot automation (`generate_screenshots.py`).

## 🤝 Contribuindo
Locais de encontro ausentes, correções de tipos históricos, correções de Matching Ball e melhorias de tradução são bem-vindas através de Issues, Pull Requests ou [Discussões no GitHub](https://github.com/RaptorClash/pkscope/discussions) — não é necessário programação para relatórios de dados ou tradução!

* Leia o [Guia de Contribuição (`CONTRIBUTING.md`)](../CONTRIBUTING.md) para começar.
* As contribuições de código seguem [`AGENTS.md`](../AGENTS.md) com verificações `flutter test` e `flutter analyze` aprovadas.
* A participação da comunidade é regida pelo nosso [Código de Conduta (`CODE_OF_CONDUCT.md`)](../CODE_OF_CONDUCT.md).
* Por favor, reporte problemas de segurança de forma privada conforme descrito em [`SECURITY.md`](../SECURITY.md).

## 🙏 Credits & Data Sources
* [PokéAPI](https://pokeapi.co/) (`BSD-3-Clause`): Base Pokémon data, species names, forms, and artwork assets.
* [Ribbons.Guide](https://github.com/SlyAceZeta/Ribbons.Guide) (`GPL-3.0`): Primary multi-language database for Ribbons & Marks.
* [PKHeX.Core](https://github.com/kwsch/PKHeX) (`GPL-3.0`): Event distribution database exporter (`mgdb_exporter`).
* [PokéWiki](https://www.pokewiki.de/) (`CC BY-NC-SA 3.0`): German fallback data for ribbon locations, in-game trades, gender differences, and shiny-lock references.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate) (`CC BY-NC-SA 2.5`): Capture rate, breeding mechanic formulas, gifts, trades, and gender difference references.
* [Bisafans](https://www.bisafans.de/): Guides and factual reference verification.
* [Glitch City Wiki](https://glitchcity.wiki/wiki/Guides:Mail_Writer_Codes): Gen 2 Mail Writer codes & glitch mechanics reference.
* [Blue Moon Falls](https://bluemoonfalls.com/pages/shinies/gen-1-shiny-hunting): Gen 1 DV Shiny Hunting guide.
* [Living Dex Community Resources](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): Regional Living Dex order references.
* [Matching Balls Guide](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): Curated Matching Ball recommendations.

Para atribuição completa a terceiros e limites de licença, veja [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md).

## 📄 Licença
* **Código-fonte** (`lib/`, `packages/`, `tool/`): Licenciado sob a [Licença Pública Geral GNU v3.0 (GPL-3.0)](../LICENSE).
* **Banco de dados (`assets/db/pokedex.sqlite`), submódulos e referências a dados externos**: Licença dividida — veja [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md) para a separação exata entre o código `GPL-3.0` e o conteúdo atribuído a terceiros (`BSD-3-Clause`, `CC BY-NC-SA 3.0`, `CC BY-NC-SA 2.5`).

**Isenção de responsabilidade:** Pokémon e todos os nomes relacionados são marcas registradas da Nintendo, Creatures Inc. e GAME FREAK inc. PKScope é um projeto de fã independente e não comercial e não é afiliado ou endossado pela Nintendo.
