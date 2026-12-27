# Security Policy

## Supported Versions

Security fixes are released on the latest stable version published from `main`.

| Version | Supported |
| :--- | :---: |
| Latest release (`v1.7.x`) | :white_check_mark: |
| Older releases (`< 1.7.0`) | :x: |

## Reporting a Vulnerability

Please **do not** report security vulnerabilities through public GitHub issues.

Instead, report them privately using GitHub Security Advisories:

**[Open a Private Security Advisory](https://github.com/RaptorClash/pkscope/security/advisories/new)**

Please include as much helpful detail as possible:
* Affected platform/version (Android, Windows, Linux, Web, CLI, TUI, or Local Live-API)
* Steps to reproduce the issue
* Potential impact and any suggested remediation

We will acknowledge your report as soon as possible and coordinate a fix before public disclosure.

## Security Posture Overview

PKScope is designed as an **offline-first, local-only** application:
* All Pokédex and user data is stored locally in SQLite databases (`pokedex.sqlite` and `user_data.sqlite`).
* There is no proprietary PKScope backend, telemetry, or advertising SDK.
* Optional Google Drive sync communicates directly between your device and your own Google Drive account via OAuth2.
* The optional Local Live-API (`pkscope` CLI / `pkscope-tui` / Emulator Lua) is authenticated and scoped to local usage; see [`docs/CLI_AND_API.md`](docs/CLI_AND_API.md) for details.
