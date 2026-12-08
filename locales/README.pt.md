# 🟣 PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | **[🇵🇹 Português](README.pt.md)** | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

**PKScope** (anteriormente *PokéVault*) é um rastreador Pokédex, Living Dex e Shiny Hunt off-line desenvolvido com Flutter e Dart para Android, Windows, Linux e Web, junto com uma CLI nativa e uma interface de usuário de terminal.

[![CI Quality Gate](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml/badge.svg)](https://github.com/RaptorClash/pkscope/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Made%20with-Flutter-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-lightgrey)
![License](https://img.shields.io/badge/License-GPL--3.0-blue.svg)

## ✨ Recursos

* **Gerenciamento de Pokédex e Living Dex:** Mantenha vários Pokédexes organizados em pastas aninhadas para qualquer jogo, região, geração ou desafio personalizado.
* **Formulário e rastreamento de tipo histórico:** Rastreie variantes regionais, Mega Evoluções, Gigantamax, diferenças de gênero e formas especiais (Unown, Vivillon, Alcremie, etc.), com tipos históricos com precisão de geração em regiões mais antigas Dexes.
* **PC Box e visualizações de lista:** Organize Pokémon em uma grade de PC Box de 30 slots ou em uma visualização de lista pesquisável com edição de caixa personalizada de arrastar e soltar e seleção de lote.
* **Guias de método e caças brilhantes:** Rastreie caças simultâneas em um painel de caça múltipla com contadores de encontro, cálculo de probabilidades em tempo real, registro de fase, cronômetros com reconhecimento de AFK, métodos filtrados de geração/edição e guias de caça passo a passo.
* **Calculadoras e cartões de compartilhamento:** Calcule taxas de captura entre gerações (incluindo *Legends: Arceus* e *Legends: Z-A*), cadeias de reprodução Shiny de várias etapas com caminhos Ditto/Baby, recomendações legais de Poké Ball e conclusão Dex de alta resolução exportável Cartões.
* **Acompanhamento de jogos ao vivo (OCR e emulador Lua):** Rastreie encontros e capturas automaticamente usando o rastreador OCR da janela da área de trabalho, o scanner OCR da câmera móvel (tela cheia, tela dividida e PiP) ou scripts Lua do emulador.
* **CLI, Terminal UI e Live-API local:** Controle Pokédexes e caças a partir do terminal via `pkscope` (com `--json`, REPL `shell` e exportação de pasta de trabalho XLSX) ou `pkscope-tui` (4 estilos visuais, suporte para mouse, sprites de pixel opcionais e 13 idiomas). Conecta-se ao vivo à GUI da área de trabalho em execução por meio de uma API REST/WebSocket autenticada ou diretamente via SQLite WAL quando off-line.
* **Armazenamento offline e sincronização em nuvem:** Executa 100% localmente em `pokedex.sqlite` e `user_data.sqlite` com atualizações incrementais de banco de dados OTA, backup e recuperação completos de SQLite/JSON/Dex seletivo e sincronização opcional do Google Drive usando patch em nível de campo fusão.
* **13 idiomas de interface de usuário e temas personalizados:** Traduzido para 13 idiomas de interface de usuário com um seletor de idioma de espécie de Pokémon independente (em 9 idiomas oficiais da franquia) e temas personalizáveis de cores claras/escuras.

## 📸 Capturas de tela

<!-- PKSCOPE:SCREENSHOTS:START -->

| Início e Pastas | Visão de Caixas PC |
| :---: | :---: |
| ![Início e Pastas](../docs/screenshots/pt/home.webp) | ![Visão de Caixas PC](../docs/screenshots/pt/dex_box.webp) |

| Detalhes do Pokémon | Painel Multi-Caça |
| :---: | :---: |
| ![Detalhes do Pokémon](../docs/screenshots/pt/pokemon_detail.webp) | ![Painel Multi-Caça](../docs/screenshots/pt/shiny_hunts_active.webp) |

| Scanner OCR ao Vivo | Interface de Terminal (pkscope-tui) |
| :---: | :---: |
| ![Scanner OCR ao Vivo](../docs/screenshots/pt/ocr_scanner.webp) | ![Interface de Terminal (pkscope-tui)](../docs/screenshots/pt/tui.webp) |

<details>
<summary>Mais telas (Edição de Caixa, Lista, Criação de Dex, Hub Shiny, Configurações)</summary>

| Edição de Caixa e Lote | Visão em Lista |
| :---: | :---: |
| ![Edição de Caixa e Lote](../docs/screenshots/pt/dex_edit.webp) | ![Visão em Lista](../docs/screenshots/pt/dex_list.webp) |

| Criação de Dex e Filtros | Hub de Caças Shiny |
| :---: | :---: |
| ![Criação de Dex e Filtros](../docs/screenshots/pt/dex_creation.webp) | ![Hub de Caças Shiny](../docs/screenshots/pt/shiny_hunts_overview.webp) |

| Configurações e Sync |
| :---: |
| ![Configurações e Sync](../docs/screenshots/pt/settings.webp) |

</details>

<!-- PKSCOPE:SCREENSHOTS:END -->

> Capturas de tela podem ser regeneradas em todos os 13 idiomas usando `python tool/generate_screenshots.py`.

## 🔄 Nota de Migração (PokéVault → PKScope)

Com a renomeação de **PokéVault** para **PKScope**, o ID do pacote Android mudou para `com.raptorclash.pkscope` (e `com.raptorclash.pkscope.dev` para compilações de desenvolvimento lado a lado). Como o Android trata um novo ID de aplicativo como um aplicativo separado:

1. O PKScope é instalado de forma limpa junto com versões mais antigas do PokéVault, sem substituir os dados existentes.
2. Para transferir dados locais manualmente, crie um backup SQLite ou JSON nas configurações do PokéVault e restaure-o dentro do PKScope.
3. O Google Drive Cloud Sync continua usando `pokevault_sync.json`, para que os backups na nuvem existentes permaneçam compatíveis entre as versões.

## 🚀 Primeiros passos

### Pré-requisitos
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (canal estável)
* Dart SDK (empacotado com Flutter)
* Python 3.10+ (para geração de banco de dados, tradução e scripts de captura de tela)

###Configuração
1. Clone o repositório:
 ```bash
   git clone https://github.com/RaptorClash/pkscope.git
   cd pkscope
   ```
2. Instale as dependências do espaço de trabalho Dart & Flutter:
 ```bash
   flutter pub get
   ```
3. *(Opcional)* Reconstrua o banco de dados de referência `assets/db/pokedex.sqlite`:
 ```bash
   python update_data.py
   python tool/data_pipeline/run_pipeline.py
   ```
 *(Passe `--skip-download` se dumps da web locais já estiverem presentes.)*
4. Execute o aplicativo:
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
dart compile exe packages/pkscope_cli/bin/pkscope.dart -o pkscope.exe
dart compile exe packages/pkscope_tui/bin/pkscope_tui.dart -o pkscope-tui.exe
```

## 📚 Arquitetura e documentação
* [Guia de arquitetura (`ARCHITECTURE.md`)](ARCHITECTURE.pt.md): gerenciamento de estado (provedor), persistência e migrações de SQLite, sincronização de mesclagem de patches do Google Drive e portas de qualidade.
* [CLI, TUI e guia de API local ao vivo (`docs/CLI_AND_API.md`)](../docs/CLI_AND_API.md): modelo de segurança, comandos CLI (`pkscope`), navegação e estilos TUI (`pkscope-tui`) e endpoints REST/WebSocket.
* [Lua Emulator Tracker Guide (`docs/LUA_TRACKER_GUIDE.md`)](../docs/LUA_TRACKER_GUIDE.md): Conectando scripts mGBA / BizHawk / DeSmuME ao PKScope.
* [Git Workflow & Release Pipeline (`docs/GIT_WORKFLOW_AND_RELEASES.md`)](../docs/locales/GIT_WORKFLOW_AND_RELEASES.pt.md): fluxo de 3 ramificações (`main`, `release/*`, `feature/*`), verificações de CI e artefatos de lançamento multiplataforma.
* [Pipeline do gerador de banco de dados (`tool/data_pipeline/README.md`)](../tool/data_pipeline/locales/README.pt.md): análise PokéAPI offline, scrapers, índices e validação SQLite.
* [Ferramentas de desenvolvimento e lançamento (`tool/README.md`)](../tool/locales/README.pt.md): aumento de versão (`bump_version.py`), sincronização de tradução (`translate_all.py`) e automação de captura de tela (`generate_screenshots.py`).

## 🤝 Contribuir
Locais de encontros ausentes, tipos de histórico errados ou correções de bola correspondente são sempre bem-vindos por meio de problemas ou solicitações pull. Para alterações de código, siga o fluxo de trabalho do repositório em [`AGENTS.md`](../AGENTS.md) e certifique-se de que `flutter test` e `flutter analyze` passem sem avisos.

## 🙏 Créditos e fontes de dados
* [PokéAPI](https://pokeapi.co/): dados básicos de Pokémon, nomes de espécies, formas e recursos de arte.
* [Recursos da comunidade Living Dex](https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v): pedido Regional Living Dex referências.
* [Guia de bolas correspondentes](https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit?gid=877479959#gid=877479959): bola correspondente selecionada recomendações.
* [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Catch_rate): Taxa de captura e fórmulas mecânicas de reprodução.

## 📄 Licença
Licenciado sob a [Licença Pública Geral GNU v3.0 (GPL-3.0)](../LICENÇA).

**Isenção de responsabilidade:** Pokémon e todos os nomes relacionados são marcas registradas da Nintendo, Creatures Inc. e GAME FREAK inc. PKScope é um projeto de fã independente e não comercial e não é afiliado ou endossado pela Nintendo.
