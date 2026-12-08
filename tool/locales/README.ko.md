# 🛠️ PKScope 개발자 및 유지 관리 도구

> **Languages / Sprachen:** [🇩🇪 Deutsch](README.de.md) | [🇬🇧 English](../README.md) | [🇫🇷 Français](README.fr.md) | [🇪🇸 Español](README.es.md) | [🇮🇹 Italiano](README.it.md) | [🇯🇵 日本語](README.ja.md) | **[🇰🇷 한국어](README.ko.md)** | [🇨🇳 简体中文](README.zh-hans.md) | [🇹🇼 繁體中文](README.zh-hant.md) | [🇵🇹 Português](README.pt.md) | [🇳🇱 Nederlands](README.nl.md) | [🇵🇱 Polski](README.pl.md) | [🇷🇺 Русский](README.ru.md)

이 디렉토리에는 개발, 테스트 범위 측정, 오프라인 데이터 파이프라인, 현지화, 릴리스 노트 생성 및 릴리스 관리를 위한 유틸리티 스크립트 및 자동화 도구가 포함되어 있습니다.

---

## 😀 도구 개요

| 스크립트/도구 | 언어 | 설명 |
| :--- | :--- | :--- |
| [`bump_version.py`](../bump_version.py) | 파이썬 3 | `pubspec.yaml` 및 Git 릴리스에 대한 자동 버전 및 빌드 번호 관리. |
| [`test_bump_version.py`](../test_bump_version.py) | 파이썬 3 | `bump_version.py`에 대한 단위 테스트 모음(SemVer 유효성 검사, 정규식 일치, CLI 플래그). |
| [`translate_all.py`](../translate_all.py) | 파이썬 3 | UI 문자열, 속어 클래스, 'locales/' 문서를 위한 자동화된 다중 엔진 번역 파이프라인입니다. |
| [`translate_release_notes.py`](../translate_release_notes.py) | 파이썬 3 | 깔끔하게 접을 수 있는 `<details>` 드롭다운 형식으로 13개 언어 모두로 GitHub 릴리스 노트를 생성합니다. |
| [`run_coverage.ps1`](../run_coverage.ps1) | 파워셸 | 코드 적용 범위를 활성화한 상태에서 테스트를 실행하고 LCOV 보고서를 생성합니다. |
| [`data_pipeline/`](../data_pipeline/locales/README.ko.md) | 파이썬 3 | `pokedex.sqlite`에 대한 스크레이퍼, JSON 가져오기 및 SQLite 컴파일 파이프라인. |

---

## 🌐 자동 번역 파이프라인(`translate_all.py`)

`translate_all.py` 스크립트는 모든 애플리케이션 문자열(`lib/i18n/strings_*.i18n.json`)을 동기화 및 번역하고, Dart 언어 레지스트리(`lib/i18n/언어_registry.g.dart`)를 생성하고, Slang 클래스를 컴파일하고, 마크다운 문서를 구조화된 `locales/` 하위 디렉터리로 변환합니다.

### 주요 기능:
* **무료 다중 엔진 캐스케이드**: 유료 API 키 없이 Bing $\rightarrow$ Google $\rightarrow$ MyMemory에서 자동으로 대체됩니다.
* **DeepL 지원 옵션**: `DEEPL_API_KEY` 환경 변수가 구성되면 DeepL이 기본 엔진으로 사용됩니다.
* **구문 및 자리 표시자 보호**: Slang 매개변수를 안전하게 마스킹합니다. (`{name}`, `{count}`), ICU 복수 블록(`{count, plural, ...}`) 및 개행(`\n`)을 사용하여 번역 API가 런타임 보간을 손상시키지 않습니다.
* **중독 방지 기능이 있는 MD5 캐시**: `tool/.translation_cache.json`에서 번역을 유지합니다. 실패하거나 변경되지 않은 소스 텍스트는 유효한 대상 번역으로 캐시되지 않습니다.
* **요청 일괄 처리**: HTTP 요청을 최소화하고 속도 제한(HTTP 429)을 피하기 위해 문자열을 구분 기호로 구분된 청크(기본값: 30)로 그룹화합니다.
* **유연한 소스 언어 및 자동 감지(`--source-lang`)**: 영어 또는 독일어 번역을 지원하고 자동으로 감지합니다. (`auto`) 영어 또는 독일어가 최근에 수정되었는지 여부.
* **마크다운 링크 및 탐색 재작성**: `locales/` 하위 디렉터리와 상위 폴더 간의 상대 링크를 자동으로 조정하고 최상위 언어 탐색 전환기를 구축합니다.

### 일반적인 CLI 명령:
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

### 파이프라인 단위 테스트:
```bash
python test/tool/test_translation_pipeline.py
```

---

## 📝 다국어 릴리스 노트 생성기(`translate_release_notes.py`)

`translate_release_notes.py` 스크립트는 릴리스 노트 초안을 지원되는 모든 13개 언어로 번역하고 이를 컴팩트하고 축소 가능한 GitHub `<details><summary>` 드롭다운으로 구성합니다. 
- 상단의 제목(`# PKScope v...`)
- 플래그 아이콘으로 한 번에 표시되는 모든 13개 언어의 깔끔한 목록
- PKScope와 100% 호환 인앱 업데이터(`UpdateHelper.filterReleaseNotes`)

### 사용법:
```bash
# 1. Write draft notes in tool/RELEASE_NOTES_DRAFT.md
# 2. Run the generator:
python tool/translate_release_notes.py

# Or specify custom input and output paths:
python tool/translate_release_notes.py my_draft.md -o RELEASE_NOTES.md

# Preview without writing output file (Dry Run):
python tool/translate_release_notes.py --dry-run
```

### 테스트:
```bash
python test/tool/test_translate_release_notes.py
```

---

## 🚀 릴리스 버전 올리기 도구 (`bump_version.py`)

`bump_version.py` 스크립트는 [Semantic Versioning (SemVer)](https://semver.org/)을 준수하면서 `pubspec.yaml`에서 애플리케이션 버전을 읽고 업데이트하며, 동시에 Flutter의 내부 빌드 번호(`+<build>`)를 자동으로 증가시킵니다.

### 1. Dry Run / 미리보기 (`--dry-run`)
현재 버전을 검사하고 파일을 수정하지 않고 계획된 변경 사항을 표시합니다:
```bash
python tool/bump_version.py 1.6.0 --dry-run
```

### 2. 버전 올리기 (빌드 번호 자동 증가)
```bash
python tool/bump_version.py 1.6.0
```

### 3. 사용자 지정 빌드 번호 지정 (`--build`)
```bash
python tool/bump_version.py 1.6.0 --build 10
```

### 4. Git 커밋 및 태그 자동 생성 (`--commit` & `--tag`)
```bash
python tool/bump_version.py 1.6.0 --commit --tag
```

### 5. 범프 도구에 대한 유닛 테스트 실행
```bash
python tool/test_bump_version.py
```

---

## 📊 코드 커버리지 (`run_coverage.ps1`)

Windows/PowerShell에서 테스트 커버리지는 다음으로 측정할 수 있습니다:
```powershell
.\tool\run_coverage.ps1
```
이는 추가 분석을 위해 `coverage/lcov.info`를 생성합니다.
