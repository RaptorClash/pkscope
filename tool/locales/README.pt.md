# 🛠️ Ferramentas de desenvolvimento e manutenção PKScope

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md) | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | **[🇵🇹 Português](README.pt.md)** | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

Este diretório contém scripts utilitários e ferramentas de automação para desenvolvimento, medição de cobertura de teste, pipelines de dados offline, localização, geração de notas de versão e gerenciamento de versão.

---

## 📌 Visão geral da ferramenta

| Script / Ferramenta | Idioma | Descrição |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | Pitão 3 | Gerenciamento automatizado de versão e número de compilação para versões `pubspec.yaml` e Git. |
| [`test_bump_version.py`](../test_bump_version.py) | Pitão 3 | Conjunto de testes de unidade para `bump_version.py` (validação SemVer, correspondência de regex, sinalizadores CLI). |
| [`translate_all.py`](../translate_all.py) | Pitão 3 | Pipeline de tradução multimecanismo automatizado para strings de UI, classes de gíria e documentação em `locales/`. |
| [`translate_release_notes.py`](../translate_release_notes.py) | Pitão 3 | Gera notas de lançamento do GitHub em todos os 13 idiomas formatados em menus suspensos `<detalhes>` recolhíveis e limpos. |
| [`run_coverage.ps1`](../run_coverage.ps1) | PowerShell | Executa testes com cobertura de código habilitada e gera um relatório LCOV. |
| [`data_pipeline/`](../data_pipeline/locales/README.pt.md) | Pitão 3 | Scrapers, importações JSON e pipeline de compilação SQLite para `pokedex.sqlite`. |

---

## 🌐 Pipeline de tradução automatizada (`translate_all.py`)

O script `translate_all.py` sincroniza e traduz todas as strings do aplicativo (`lib/i18n/strings_*.i18n.json`), gera o registro da linguagem Dart (`lib/i18n/language_registry.g.dart`), compila classes de gíria e traduz a documentação de markdown em subdiretórios estruturados `locales/`.

### Principais recursos:
* **Cascata multi-motor gratuita**: recorre automaticamente ao Bing $\rightarrow$ Google $\rightarrow$ MyMemory sem exigir chaves de API pagas.
* **Suporte opcional ao DeepL**: quando a variável de ambiente `DEEPL_API_KEY` é configurada, o DeepL é usado como mecanismo principal.
* **Sintaxe e espaço reservado Proteção**: Mascara com segurança parâmetros de gíria (`{name}`, `{count}`), blocos plurais ICU (`{count, plural, ...}`) e novas linhas (`\n`) para que APIs de tradução não corrompam a interpolação de tempo de execução.
* **Cache MD5 com Anti-Envenenamento**: Persiste traduções em `ferramenta/.translation_cache.json`. Textos de origem com falha/inalterados nunca são armazenados em cache como traduções de destino válidas.
* **Solicitação em lote**: agrupa strings em pedaços (padrão: 30) separados por delimitadores para minimizar solicitações HTTP e evitar limites de taxa (HTTP 429).
* **Idioma de origem flexível e detecção automática (`--source-lang`)**: Suporta tradução do inglês ou alemão e automaticamente detecta (`auto`) se o inglês ou o alemão foi modificado mais recentemente.
* **Link Markdown e reescrita de navegação**: ajusta automaticamente os links relativos entre os subdiretórios `locales/` e as pastas pai e cria os principais alternadores de navegação nos idiomas.

### Comandos CLI comuns:
```bash
# Run full pipeline (UI strings + documentation + Slang compilation)
python tool/translate_all.py

# Dry run preview without making API calls or modifying files
python tool/translate_all.py --dry-run

# Only translate Flutter UI strings
python tool/translate_all.py --app-only

# Only translate documentation (with automatic source language detection)
python tool/translate_all.py --docs-only

# Translate documentation explicitly using English as source
python tool/translate_all.py --docs-only --source-lang en

# Translate only a specific language (e.g. French)
python tool/translate_all.py --lang fr

# Run with 4 concurrent worker threads
python tool/translate_all.py --workers 4
```

### Testes unitários de pipeline:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 Gerador de notas de versão multilíngue (`translate_release_notes.py`)

O script `translate_release_notes.py` traduz rascunhos de notas de lançamento em todos os 13 idiomas suportados e os estrutura em menus suspensos compactos e dobráveis `<details><summary>` do GitHub:
- Título no topo (`# PKScope v...`)
- Lista limpa de todos os 13 idiomas visíveis ao mesmo tempo com ícones de bandeira
- 100% compatível com Atualizador no aplicativo do PKScope (`UpdateHelper.filterReleaseNotes`)

### Uso:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### Testes:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 Ferramenta de Atualização de Versão (`bump_version.py`)

O script `bump_version.py` lê e atualiza a versão do aplicativo em `pubspec.yaml`, seguindo o [Versionamento Semântico (SemVer)](https://semver.org/), enquanto incrementa automaticamente o número de build interno do Flutter (`+<build>`).

### 1. Execução de Teste / Visualização (`--dry-run`)
Inspeciona a versão atual e exibe as alterações planejadas sem modificar nenhum arquivo:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. Atualizar Versão (Incremento automático do número de build)
```bash
python tool/bump_version.py 1.6.0
```

### 3. Especificar Número de Build Personalizado (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Criar Commit e Tag no Git Automaticamente (`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. Executar Testes Unitários para a Ferramenta de Atualização
```bash
python tool/test_bump_version.py
```

---

## 📊 Cobertura de Código (`run_coverage.ps1`)

No Windows/PowerShell, a cobertura de teste pode ser medida com:
```powershell
.\tool\run_coverage.ps1
```
Isso gera `coverage/lcov.info` para análise posterior.
