# 🟣 PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | **[🇵🇹 Português](README.pt.md)** | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (anteriormente *PokéVault*) é um rastreador Pokédex, Living Dex e Shiny Hunt off-line desenvolvido com Flutter e Dart para Android, Windows, Linux e Web, junto com uma CLI nativa e uma interface de usuário de terminal.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Recursos

* **Gerenciamento de Pokédex e Living Dex:** Organização multi-Dex dentro de pastas aninhadas para jogos individuais, regiões, gerações ou desafios personalizados.
* **Formulário e rastreamento de tipo histórico:** Suporte para variantes regionais, Mega Evoluções, Gigantamax, diferenças de gênero e formas especiais (Unown, Vivillon, Alcremie, etc.), incluindo tipos históricos com precisão de geração em Dexes regionais mais antigos.
* **PC Box e visualizações de lista:** Grade interativa de PC Box de 30 slots e visualização de lista pesquisável com edição de caixa personalizada de arrastar e soltar e seleção de lote.
* **Guias de métodos e caças brilhantes:** Painel de múltiplas buscas com contadores de encontros, cálculo de probabilidades em tempo real, registro de fase, temporizadores com reconhecimento de AFK, métodos filtrados de geração/edição e guias de caça passo a passo.
* **Calculadoras e cartões de compartilhamento:** Calculadora de taxa de captura entre gerações (incluindo *Legends: Arceus* e *Legends: Z-A*), cadeias de reprodução Shiny de várias etapas com caminhos Ditto/Baby, recomendações legais de Poké Ball e cartões de compartilhamento de conclusão Dex de alta resolução. Scanner OCR (tela inteira, tela dividida e PiP) e scripts Lua do emulador.
* **CLI, Terminal UI e API local ao vivo:** Automação completa do terminal via `pkscope` (`--json`, REPL `shell`, exportação de pasta de trabalho XLSX) e `pkscope-tui` (4 estilos visuais, suporte para mouse, sprites de pixel opcionais e 13 idiomas), conectado ao vivo por meio de uma API REST/WebSocket autenticada ou diretamente ao SQLite WAL quando off-line.
* **Armazenamento off-line e sincronização na nuvem:** Armazenamento local em `pokedex.sqlite` e `user_data.sqlite` com atualizações incrementais de banco de dados OTA, backup e recuperação completos de SQLite/JSON/Dex seletivo e sincronização opcional do Google Drive usando patch em nível de campo fusão.
* **13 idiomas de UI e temas personalizados:** Localização completa em 13 idiomas de UI, um seletor independente de idioma de espécies de Pokémon em 9 idiomas oficiais da franquia e temas personalizáveis de cores claras/escuras.

## 📸 Capturas de tela

<!-- PKSCOPE:SCREENSHOTS:START -->

| Início e Pastas | Visão de Caixas PC (30 slots) |
| :---: | :---: |
| ![Início e Pastas](../docs/screenshots/pt/home.webp) | ![Visão de Caixas PC (30 slots)](../docs/screenshots/pt/dex_box.webp) |

| Detalhes & Poké Bolas combinando | Rastreador de Caças Shiny |
| :---: | :---: |
| ![Detalhes & Poké Bolas combinando](../docs/screenshots/pt/pokemon_detail.webp) | ![Rastreador de Caças Shiny](../docs/screenshots/pt/shiny_hunts_overview.webp) |

| Rastreador OCR Desktop (Windows / Linux) | Scanner OCR Câmera Mobile (Android) |
| :---: | :---: |
| ![Rastreador OCR Desktop (Windows / Linux)](../docs/screenshots/pt/ocr_desktop.webp) | ![Scanner OCR Câmera Mobile (Android)](../docs/screenshots/pt/ocr_scanner.webp) |

<details>
<summary>Mais telas (Edição de Caixa, Gerenciar Caixas, Lista, Criar Dex, Nova Caça, Multi-Caça, Terminal UI, Configurações)</summary>

| Edição e Seleção em Lote | Gerenciar Caixas & Grade |
| :---: | :---: |
| ![Edição e Seleção em Lote](../docs/screenshots/pt/dex_edit.webp) | ![Gerenciar Caixas & Grade](../docs/screenshots/pt/box_manage.webp) |

| Visão em Lista | Criação de Dex e Filtros |
| :---: | :---: |
| ![Visão em Lista](../docs/screenshots/pt/dex_list.webp) | ![Criação de Dex e Filtros](../docs/screenshots/pt/dex_creation.webp) |

| Iniciar Nova Caça Shiny | Painel Multi-Caça |
| :---: | :---: |
| ![Iniciar Nova Caça Shiny](../docs/screenshots/pt/shiny_hunt_create.webp) | ![Painel Multi-Caça](../docs/screenshots/pt/shiny_hunts_active.webp) |

| Interface de Terminal (pkscope-tui) | Configurações e Sync |
| :---: | :---: |
| ![Interface de Terminal (pkscope-tui)](../docs/screenshots/pt/tui.webp) | ![Configurações e Sync](../docs/screenshots/pt/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> As capturas de tela podem ser regeneradas em todos os 13 idiomas usando `python tool/generate_screenshots.py`.

## 🚀 Primeiros passos

### Pré-requisitos
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canal estável)
* Dart SDK (empacotado com Flutter)
* Python 3.10+ (para geração de banco de dados, tradução e scripts de captura de tela)

###Configuração
1. Clone do repositório:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Instalação de dependência:
 ```bash
   flutter pub get
   ```
3. *(Opcional)* Reconstrução do banco de dados de referência `assets/db/pokedex.sqlite` empacotado (`--skip-download` reutiliza dumps da web locais existentes):
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
4. Lançamento do aplicativo:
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

## 📚 Arquitetura e documentação
* [Guia de arquitetura (`ARCHITECTURE.md`)](ARCHITECTURE.pt.md): gerenciamento de estado (provedor), persistência e migrações de SQLite, sincronização de mesclagem de patches do Google Drive e portas de qualidade.
* [CLI, TUI e guia de API local ao vivo (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): modelo de segurança, comandos CLI (`pkscope`), navegação e estilos TUI (`pkscope-tui`) e endpoints REST/WebSocket.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Conectando scripts mGBA / BizHawk / DeSmuME ao PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.pt.md): fluxo de 3 ramificações (`main`, `release/*`, `feature/*`), verificações de CI e artefatos de lançamento multiplataforma.
* [Pipeline do gerador de banco de dados (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.pt.md): análise PokéAPI offline, scrapers, índices e validação SQLite.
* [Ferramentas de desenvolvimento e lançamento (`tool/README.md`)](../tool/locales/README.pt.md): aumento de versão (`bump_version.py`), sincronização de tradução (`translate_all.py`) e automação de captura de tela (`generate_screenshots.py`).

## 🤝 Contribuindo
Localizações de encontros ausentes, correções de tipos históricos e correções de Bola Correspondente são bem-vindas através de Issues ou Pull Requests. Contribuições de código seguem o fluxo de trabalho em [`AGENTS.md`](../AGENTS.md) com as verificações `flutter test` e `flutter analyze` aprovadas.

## 🙏 Créditos e fontes de dados
* [PokéAPI](https://pokeapi.co/): dados básicos de Pokémon, nomes de espécies, formas e recursos de arte.
* [Recursos da comunidade Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): pedido Regional Living Dex referências.
* [Guia de bolas correspondentes](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): bola correspondente selecionada recomendações.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Taxa de captura e fórmulas mecânicas de reprodução.

## 📄 Licença
Licenciado sob a [Licença Pública Geral GNU v3.0 (GPL-3.0)](../LICENÇA).

**Isenção de responsabilidade:** Pokémon e todos os nomes relacionados são marcas registradas da Nintendo, Creatures Inc. e GAME FREAK inc. PKScope é um projeto de fã independente e não comercial e não é afiliado ou endossado pela Nintendo.
