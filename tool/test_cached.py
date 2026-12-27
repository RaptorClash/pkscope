#!/usr/bin/env python3
"""Go-style cached test runner for PKScope (Flutter, Dart workspace packages, Python tools).

Skips unchanged passing test files by hashing the transitive dependency closure
(Dart import/export/part directives, Python AST local imports, statically referenced
assets/fixtures, directory rules, pubspec.lock, SDK versions, and test env vars).
"""

from __future__ import annotations

import argparse
import ast
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Callable, Mapping
from urllib.parse import unquote

CACHE_SCHEMA_VERSION = 1
DEFAULT_CACHE_REL = Path(".dart_tool") / "pkscope_test_cache.json"
TEST_TEMP_DIR_NAMES: tuple[str, ...] = ("pkscope_test_dbs", "pokevault_test_dbs")
STALE_TEST_TEMP_PREFIXES: tuple[str, ...] = (
    "shiny_hunt_sync_test_",
    "pokevault_",
    "pkscope_",
    "pv_unified_screen_",
    "pv_cloud_prefs_",
    "pv_manual_sync_prefs_",
    "pv_app_ota_test_",
    "shiny_lock_",
    "cap_pikachu_test_",
    "cosplay_starter_",
    "ribbon_guide_widget_test_",
)
DEFAULT_STALE_PREFIX_MAX_AGE_SECONDS: float = 3600.0

WORKSPACE_PACKAGES: dict[str, Path] = {
    "pkscope": Path("lib"),
    "pkscope_core": Path("packages/pkscope_core/lib"),
    "pkscope_cli": Path("packages/pkscope_cli/lib"),
    "pkscope_tui": Path("packages/pkscope_tui/lib"),
}

PACKAGE_DIRS: list[Path] = [
    Path("packages/pkscope_core"),
    Path("packages/pkscope_cli"),
    Path("packages/pkscope_tui"),
]

MAX_BATCH_CHARS = 12000
MAX_BATCH_FILES = 80

_DART_DIRECTIVE_RE = re.compile(
    r"""(?ms)\b(?:import|export|part(?:\s+of)?)\s+(['"])([^'"]+)\1"""
)
_DART_CONDITIONAL_URI_RE = re.compile(
    r"""\bif\s*\([^)]*\)\s*(['"])([^'"]+)\1"""
)
_ASSET_LITERAL_RE = re.compile(
    r"""(['"])((?:assets|lib/i18n|test|tool)/[A-Za-z0-9_./\-]+)\1"""
)


def _to_posix_rel(path: Path, repo_root: Path) -> str:
    return path.resolve().relative_to(repo_root.resolve()).as_posix()


def strip_dart_comments(source: str) -> str:
    """Strips // line comments and /* ... */ block comments while preserving string literals."""
    out: list[str] = []
    i = 0
    n = len(source)
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""

        # Raw strings r'...' / r"..." / r'''...''' / r"""..."""
        if ch == "r" and nxt in ("'", '"'):
            quote = source[i + 1 : i + 4] if source[i + 1 : i + 4] in ("'''", '"""') else nxt
            out.append("r")
            out.append(quote)
            i += 1 + len(quote)
            while i < n:
                if source.startswith(quote, i):
                    out.append(quote)
                    i += len(quote)
                    break
                out.append(source[i])
                i += 1
            continue

        # Normal single/double/triple-quoted strings
        if ch in ("'", '"'):
            quote = source[i : i + 3] if source[i : i + 3] in ("'''", '"""') else ch
            out.append(quote)
            i += len(quote)
            while i < n:
                if source[i] == "\\":
                    out.append(source[i : i + 2])
                    i += 2
                    continue
                if source.startswith(quote, i):
                    out.append(quote)
                    i += len(quote)
                    break
                out.append(source[i])
                i += 1
            continue

        # Line comment
        if ch == "/" and nxt == "/":
            i += 2
            while i < n and source[i] != "\n":
                i += 1
            continue

        # Block comment (supports nesting in Dart)
        if ch == "/" and nxt == "*":
            depth = 1
            i += 2
            while i < n and depth > 0:
                if source[i] == "/" and i + 1 < n and source[i + 1] == "*":
                    depth += 1
                    i += 2
                elif source[i] == "*" and i + 1 < n and source[i + 1] == "/":
                    depth -= 1
                    i += 2
                else:
                    if source[i] == "\n":
                        out.append("\n")
                    i += 1
            continue

        out.append(ch)
        i += 1
    return "".join(out)


def parse_dart_directives(source: str) -> list[str]:
    """Extracts Dart import/export/part/part of URIs (including conditional imports)."""
    cleaned = strip_dart_comments(source)
    uris: list[str] = []

    # Parse statement-by-statement for directives so conditional `if (...) '...'` URIs
    # following an import/export are also captured.
    for stmt in cleaned.split(";"):
        m = _DART_DIRECTIVE_RE.search(stmt)
        if not m:
            continue
        uris.append(m.group(2))
        for cond in _DART_CONDITIONAL_URI_RE.finditer(stmt[m.end() :]):
            uris.append(cond.group(2))
    return uris


def extract_dart_asset_refs(source: str, repo_root: Path) -> set[Path]:
    """Detects string literals referencing existing repo files (assets, i18n JSONs, fixtures)."""
    refs: set[Path] = set()
    resolved_root = repo_root.resolve()
    for match in _ASSET_LITERAL_RE.finditer(source):
        rel = match.group(2)
        candidate = (resolved_root / rel).resolve()
        try:
            candidate.relative_to(resolved_root)
        except ValueError:
            continue
        if candidate.is_file():
            refs.add(candidate)
    return refs


def resolve_dart_uri(
    uri: str,
    current_file: Path,
    repo_root: Path,
    workspace_packages: dict[str, Path] | None = None,
) -> Path | None:
    """Resolves a Dart URI to an existing file inside repo_root, or None for SDK/external packages."""
    if not uri or uri.startswith("dart:"):
        return None
    packages = workspace_packages or WORKSPACE_PACKAGES
    resolved_root = repo_root.resolve()

    if uri.startswith("package:"):
        rest = uri[len("package:") :]
        if "/" not in rest:
            return None
        pkg_name, pkg_rel = rest.split("/", 1)
        if pkg_name not in packages:
            return None
        candidate = (resolved_root / packages[pkg_name] / pkg_rel).resolve()
    else:
        candidate = (current_file.resolve().parent / uri).resolve()

    try:
        candidate.relative_to(resolved_root)
    except ValueError:
        return None

    return candidate if candidate.is_file() else None


def _ancestor_test_configs(test_file: Path, repo_root: Path) -> set[Path]:
    configs: set[Path] = set()
    resolved_root = repo_root.resolve()
    cur = test_file.resolve().parent
    while True:
        cfg = cur / "flutter_test_config.dart"
        if cfg.is_file():
            configs.add(cfg)
        if cur == resolved_root or cur == cur.parent:
            break
        cur = cur.parent
    return configs


def _explicit_glob_deps(test_rel_posix: str, repo_root: Path) -> set[Path]:
    deps: set[Path] = set()
    resolved_root = repo_root.resolve()

    if test_rel_posix.startswith("test/i18n/") or test_rel_posix == "test/i18n/localization_parity_test.dart":
        i18n_dir = resolved_root / "lib" / "i18n"
        if i18n_dir.is_dir():
            deps.update(p.resolve() for p in i18n_dir.glob("strings_*.i18n.json") if p.is_file())

    if test_rel_posix.startswith("test/screenshots/"):
        fixtures_dir = resolved_root / "test" / "screenshots" / "fixtures"
        if fixtures_dir.is_dir():
            deps.update(p.resolve() for p in fixtures_dir.rglob("*") if p.is_file())
        db_file = resolved_root / "assets" / "db" / "pokedex.sqlite"
        if db_file.is_file():
            deps.add(db_file.resolve())

    if test_rel_posix.startswith("test/tool/") or test_rel_posix == "tool/test_bump_version.py":
        for pat in ("tool/*.py", ".github/workflows/*.yml"):
            deps.update(p.resolve() for p in resolved_root.glob(pat) if p.is_file())
        for single in ("AppImageBuilder.yml", "pubspec.yaml"):
            cand = resolved_root / single
            if cand.is_file():
                deps.add(cand.resolve())

    if test_rel_posix.startswith("tool/data_pipeline/"):
        dp_dir = resolved_root / "tool" / "data_pipeline"
        if dp_dir.is_dir():
            deps.update(p.resolve() for p in dp_dir.glob("*.py") if p.is_file())

    return deps


def _compute_python_dependencies(
    test_file: Path,
    repo_root: Path,
    ast_cache: dict[Path, list[Path]] | None = None,
) -> set[Path]:
    resolved_root = repo_root.resolve()
    visited: set[Path] = set()
    queue: list[Path] = [test_file.resolve()]

    while queue:
        cur = queue.pop()
        if cur in visited or not cur.is_file():
            continue
        visited.add(cur)

        if ast_cache is not None and cur in ast_cache:
            neighbors = ast_cache[cur]
        else:
            neighbors = []
            try:
                src = cur.read_text(encoding="utf-8")
                tree = ast.parse(src, filename=str(cur))
            except (OSError, SyntaxError, UnicodeDecodeError):
                tree = None
            if tree is not None:
                for node in ast.walk(tree):
                    mod_names: list[str] = []
                    if isinstance(node, ast.Import):
                        mod_names.extend(alias.name for alias in node.names)
                    elif isinstance(node, ast.ImportFrom):
                        if node.level > 0:
                            base = cur.parent
                            for _ in range(node.level - 1):
                                base = base.parent
                            if node.module:
                                rel_parts = node.module.split(".")
                                cand_py = (base.joinpath(*rel_parts)).with_suffix(".py")
                                cand_pkg = base.joinpath(*rel_parts, "__init__.py")
                                for cand in (cand_py, cand_pkg):
                                    if cand.is_file():
                                        neighbors.append(cand.resolve())
                            for alias in node.names:
                                cand_py = (base / alias.name).with_suffix(".py")
                                if cand_py.is_file():
                                    neighbors.append(cand_py.resolve())
                        elif node.module:
                            mod_names.append(node.module)
                    for mod in mod_names:
                        parts = mod.split(".")
                        for search_base in (cur.parent, resolved_root, resolved_root / "tool", resolved_root / "tool" / "data_pipeline"):
                            cand_py = search_base.joinpath(*parts).with_suffix(".py")
                            cand_pkg = search_base.joinpath(*parts, "__init__.py")
                            for cand in (cand_py, cand_pkg):
                                r = cand.resolve()
                                try:
                                    r.relative_to(resolved_root)
                                except ValueError:
                                    continue
                                if r.is_file():
                                    neighbors.append(r)
            if ast_cache is not None:
                ast_cache[cur] = neighbors

        for nb in neighbors:
            if nb not in visited:
                queue.append(nb)

    rel_posix = _to_posix_rel(test_file, resolved_root)
    visited.update(_explicit_glob_deps(rel_posix, resolved_root))
    return visited


def compute_test_dependencies(
    test_file: Path,
    repo_root: Path,
    suite: str,
    workspace_packages: dict[str, Path] | None = None,
    parsed_cache: dict[Path, tuple[list[str], set[Path]]] | None = None,
) -> set[Path]:
    """Computes the full transitive file dependency set for a test file."""
    resolved_root = repo_root.resolve()
    resolved_test = test_file.resolve()

    if suite == "python":
        return _compute_python_dependencies(resolved_test, resolved_root)

    packages = workspace_packages or WORKSPACE_PACKAGES
    visited_dart: set[Path] = set()
    all_deps: set[Path] = set()
    queue: list[Path] = [resolved_test]

    for cfg in _ancestor_test_configs(resolved_test, resolved_root):
        queue.append(cfg.resolve())

    while queue:
        cur = queue.pop()
        if cur in visited_dart or not cur.is_file():
            continue
        visited_dart.add(cur)
        all_deps.add(cur)

        if parsed_cache is not None and cur in parsed_cache:
            uris, asset_refs = parsed_cache[cur]
        else:
            try:
                src = cur.read_text(encoding="utf-8")
            except (OSError, UnicodeDecodeError):
                uris, asset_refs = [], set()
            else:
                uris = parse_dart_directives(src)
                asset_refs = extract_dart_asset_refs(src, resolved_root)
            if parsed_cache is not None:
                parsed_cache[cur] = (uris, asset_refs)

        all_deps.update(asset_refs)

        for uri in uris:
            target = resolve_dart_uri(uri, cur, resolved_root, packages)
            if target is not None and target not in visited_dart:
                queue.append(target)

    rel_posix = _to_posix_rel(resolved_test, resolved_root)
    all_deps.update(_explicit_glob_deps(rel_posix, resolved_root))
    return all_deps


def _sha256_file(path: Path, file_hash_cache: dict[Path, str] | None = None) -> str:
    resolved = path.resolve()
    if file_hash_cache is not None and resolved in file_hash_cache:
        return file_hash_cache[resolved]
    h = hashlib.sha256()
    with resolved.open("rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    digest = h.hexdigest()
    if file_hash_cache is not None:
        file_hash_cache[resolved] = digest
    return digest


_SUITE_TOOLCHAINS: dict[str, set[str]] = {
    "flutter": {"flutter", "python"},
    "packages": {"dart", "python"},
    "python": {"python"},
}


def detect_toolchain_versions(suites: set[str] | None = None) -> dict[str, str]:
    """Detects local Flutter, Dart, and Python version strings for the requested suites."""
    wanted = suites if suites is not None else {"flutter", "packages", "python"}
    versions: dict[str, str] = {
        "python": sys.version.split()[0],
    }
    needed_tools: list[str] = []
    if "flutter" in wanted:
        needed_tools.append("flutter")
    if "packages" in wanted:
        needed_tools.append("dart")
    for tool_name in needed_tools:
        exe = shutil.which(tool_name)
        if not exe:
            versions[tool_name] = "missing"
            continue
        try:
            proc = subprocess.run(
                [exe, "--version"],
                capture_output=True,
                text=True,
                timeout=15,
                check=False,
            )
            first_line = (proc.stdout or proc.stderr or "").strip().splitlines()
            versions[tool_name] = first_line[0].strip() if first_line else "unknown"
        except (OSError, subprocess.SubprocessError):
            versions[tool_name] = "unknown"
    return versions


def build_env_salt(
    repo_root: Path,
    suite: str,
    toolchain_versions: dict[str, str] | None = None,
    env: Mapping[str, str] | None = None,
    file_hash_cache: dict[Path, str] | None = None,
) -> dict[str, Any]:
    """Builds the global environment & dependency salt for a test suite."""
    resolved_root = repo_root.resolve()
    versions = (
        toolchain_versions
        if toolchain_versions is not None
        else detect_toolchain_versions(suites={suite})
    )
    env_map = env if env is not None else os.environ

    tracked_env: dict[str, str] = {}
    for k in sorted(env_map):
        if k in ("GENERATE_SCREENSHOTS", "SCREENSHOT_LANGS", "CI") or k.startswith("PKSCOPE_"):
            tracked_env[k] = env_map[k]

    lockfiles: dict[str, str] = {}
    for rel in ("pubspec.yaml", "pubspec.lock"):
        p = resolved_root / rel
        if p.is_file():
            lockfiles[rel] = _sha256_file(p, file_hash_cache)
    for pkg_dir in PACKAGE_DIRS:
        p = resolved_root / pkg_dir / "pubspec.yaml"
        if p.is_file():
            lockfiles[(pkg_dir / "pubspec.yaml").as_posix()] = _sha256_file(p, file_hash_cache)

    return {
        "schema_version": CACHE_SCHEMA_VERSION,
        "suite": suite,
        "toolchain": versions,
        "lockfiles": lockfiles,
        "env": tracked_env,
    }


def compute_fingerprint(
    test_file: Path,
    repo_root: Path,
    suite: str,
    env_salt: dict[str, Any],
    file_hash_cache: dict[Path, str] | None = None,
    parsed_cache: dict[Path, tuple[list[str], set[Path]]] | None = None,
) -> tuple[str, dict[str, str]]:
    """Computes an overall SHA-256 fingerprint and per-dependency hash map."""
    resolved_root = repo_root.resolve()
    deps = compute_test_dependencies(
        test_file,
        resolved_root,
        suite=suite,
        parsed_cache=parsed_cache,
    )
    dep_hashes: dict[str, str] = {}
    for dep in sorted(deps, key=lambda p: _to_posix_rel(p, resolved_root)):
        if dep.is_file():
            dep_hashes[_to_posix_rel(dep, resolved_root)] = _sha256_file(dep, file_hash_cache)

    payload = json.dumps(
        {
            "salt": env_salt,
            "deps": dep_hashes,
        },
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    overall_hash = hashlib.sha256(payload).hexdigest()
    return overall_hash, dep_hashes


def _normalize_report_suite_path(
    raw_path: str,
    repo_root: Path,
    base_dir: Path | None = None,
) -> str | None:
    if not raw_path:
        return None
    cleaned = raw_path
    if cleaned.startswith("file:///"):
        cleaned = unquote(cleaned[len("file:///") :])
        # On POSIX file:///repo/... leaves "repo/..." unless we keep leading slash
        if not (len(cleaned) >= 2 and cleaned[1] == ":"):
            cleaned = "/" + cleaned
    p = Path(cleaned)
    anchor = (base_dir or repo_root).resolve()
    if not p.is_absolute():
        p = (anchor / p).resolve()
    else:
        p = p.resolve()
    try:
        return p.relative_to(repo_root.resolve()).as_posix()
    except ValueError:
        return cleaned.replace("\\", "/")


def parse_dart_json_report(
    report_text: str,
    repo_root: Path,
    base_dir: Path | None = None,
) -> dict[str, str]:
    """Parses `flutter test` / `dart test` JSON reporter output into per-file pass/fail status.

    Incomplete/truncated runs (missing `done` event or unfinished `testStart`) never return `"passed"`.
    """
    suite_paths: dict[int, str] = {}
    tests_to_suite: dict[int, int] = {}
    tests_unfinished: dict[int, set[int]] = {}
    suite_failed: dict[int, bool] = {}
    saw_done = False

    for line in report_text.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if not isinstance(event, dict):
            continue

        etype = event.get("type")
        if etype == "suite":
            suite_obj = event.get("suite") or {}
            sid = suite_obj.get("id")
            raw_path = suite_obj.get("path")
            if isinstance(sid, int) and isinstance(raw_path, str):
                norm = _normalize_report_suite_path(raw_path, repo_root, base_dir=base_dir)
                if norm:
                    suite_paths[sid] = norm
                    suite_failed.setdefault(sid, False)
                    tests_unfinished.setdefault(sid, set())

        elif etype == "testStart":
            t_obj = event.get("test") or {}
            tid = t_obj.get("id")
            sid = t_obj.get("suiteID")
            if isinstance(tid, int) and isinstance(sid, int):
                tests_to_suite[tid] = sid
                tests_unfinished.setdefault(sid, set()).add(tid)

        elif etype == "error":
            tid = event.get("testID")
            sid = tests_to_suite.get(tid) if isinstance(tid, int) else None
            if sid is not None:
                suite_failed[sid] = True

        elif etype == "testDone":
            tid = event.get("testID")
            sid = tests_to_suite.get(tid) if isinstance(tid, int) else None
            result = event.get("result")
            if sid is not None:
                if isinstance(tid, int):
                    tests_unfinished.setdefault(sid, set()).discard(tid)
                if result not in ("success", None):
                    suite_failed[sid] = True

        elif etype == "done":
            saw_done = True

    results: dict[str, str] = {}
    for sid, rel_path in suite_paths.items():
        if suite_failed.get(sid, False):
            results[rel_path] = "failed"
        elif saw_done and not tests_unfinished.get(sid):
            results[rel_path] = "passed"
        else:
            results[rel_path] = "incomplete"
    return results


def chunk_paths_for_cli(
    paths: list[str],
    max_chars: int = MAX_BATCH_CHARS,
    max_files: int = MAX_BATCH_FILES,
) -> list[list[str]]:
    """Splits file lists into batches safe for Windows command-line length limits."""
    batches: list[list[str]] = []
    cur: list[str] = []
    cur_chars = 0
    for path in paths:
        added_chars = len(path) + 1
        if cur and (len(cur) >= max_files or cur_chars + added_chars > max_chars):
            batches.append(cur)
            cur = []
            cur_chars = 0
        cur.append(path)
        cur_chars += added_chars
    if cur:
        batches.append(cur)
    return batches


def load_cache(cache_path: Path) -> dict[str, Any]:
    """Loads cache JSON safely, returning an empty structure on missing/corrupt files."""
    empty = {"schema_version": CACHE_SCHEMA_VERSION, "tests": {}}
    if not cache_path.is_file():
        return empty
    try:
        data = json.loads(cache_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, UnicodeDecodeError):
        return empty
    if not isinstance(data, dict) or data.get("schema_version") != CACHE_SCHEMA_VERSION:
        return empty
    tests = data.get("tests")
    if not isinstance(tests, dict):
        return empty
    return {"schema_version": CACHE_SCHEMA_VERSION, "tests": tests}


def save_cache_atomic(cache_path: Path, data: dict[str, Any]) -> None:
    """Writes cache JSON atomically via temp file + os.replace."""
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=".pkscope_cache_",
        suffix=".tmp",
        dir=str(cache_path.parent),
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, sort_keys=True)
        os.replace(tmp_path, cache_path)
    finally:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass


def explain_cache_status(
    test_rel: str,
    current_hash: str,
    current_deps: dict[str, str],
    current_salt: dict[str, Any],
    cache_data: dict[str, Any],
) -> str:
    """Explains why a test file is cached or dirty."""
    entry = (cache_data.get("tests") or {}).get(test_rel)
    if not isinstance(entry, dict):
        return f"MISS {test_rel}: never run / not in cache ({len(current_deps)} deps)"
    if entry.get("status") != "passed":
        return f"MISS {test_rel}: previous status was '{entry.get('status')}'"
    if entry.get("hash") == current_hash:
        return f"HIT  {test_rel}: cached (passed, {len(current_deps)} deps unchanged)"

    reasons: list[str] = []
    old_salt = entry.get("salt") or {}
    if old_salt != current_salt:
        for key in ("schema_version", "toolchain", "lockfiles", "env"):
            if old_salt.get(key) != current_salt.get(key):
                reasons.append(f"salt.{key} changed")

    old_deps = entry.get("deps") or {}
    added = sorted(set(current_deps) - set(old_deps))
    removed = sorted(set(old_deps) - set(current_deps))
    changed = sorted(k for k in set(current_deps) & set(old_deps) if current_deps[k] != old_deps[k])

    for item in changed[:10]:
        reasons.append(f"modified: {item}")
    for item in added[:5]:
        reasons.append(f"added dep: {item}")
    for item in removed[:5]:
        reasons.append(f"removed dep: {item}")

    if not reasons:
        reasons.append("fingerprint mismatch")
    return f"MISS {test_rel}: " + "; ".join(reasons)


def discover_tests(
    repo_root: Path,
    suites: list[str] | None = None,
    path_filters: list[str] | None = None,
) -> list[tuple[str, str]]:
    """Discovers test files across flutter, packages, and python suites."""
    resolved_root = repo_root.resolve()
    wanted_suites = set(suites) if suites else {"flutter", "packages", "python"}
    discovered: list[tuple[str, str]] = []

    if "flutter" in wanted_suites:
        test_root = resolved_root / "test"
        if test_root.is_dir():
            for f in sorted(test_root.rglob("*_test.dart")):
                rel = _to_posix_rel(f, resolved_root)
                if not rel.startswith("test/tool/"):
                    discovered.append(("flutter", rel))

    if "packages" in wanted_suites:
        for pkg_dir in PACKAGE_DIRS:
            pkg_test = resolved_root / pkg_dir / "test"
            if pkg_test.is_dir():
                for f in sorted(pkg_test.rglob("*_test.dart")):
                    discovered.append(("packages", _to_posix_rel(f, resolved_root)))

    if "python" in wanted_suites:
        py_candidates: list[Path] = []
        bump_test = resolved_root / "tool" / "test_bump_version.py"
        if bump_test.is_file():
            py_candidates.append(bump_test)
        tool_tests_dir = resolved_root / "test" / "tool"
        if tool_tests_dir.is_dir():
            py_candidates.extend(sorted(tool_tests_dir.glob("test_*.py")))
        # Note: tool/data_pipeline/test_scrape_shiny_locks.py is intentionally excluded
        # from this stdlib-only suite because build_database.py imports openpyxl & bs4.
        for rel_dp_test in (
            "test_validate_database.py",
            "test_update_location_languages.py",
            "test_update_cap_locks_and_trades.py",
        ):
            dp_test = resolved_root / "tool" / "data_pipeline" / rel_dp_test
            if dp_test.is_file():
                py_candidates.append(dp_test)
        for f in py_candidates:
            discovered.append(("python", _to_posix_rel(f, resolved_root)))

    if not path_filters:
        return discovered

    normalized_filters: list[str] = []
    for raw in path_filters:
        p = Path(raw)
        if not p.is_absolute():
            p = (resolved_root / p).resolve()
        else:
            p = p.resolve()
        try:
            rel = p.relative_to(resolved_root).as_posix()
        except ValueError:
            rel = raw.replace("\\", "/").strip("/")
        normalized_filters.append(rel.rstrip("/"))

    filtered: list[tuple[str, str]] = []
    for suite, rel in discovered:
        for filt in normalized_filters:
            if filt == "." or rel == filt or rel.startswith(filt + "/"):
                filtered.append((suite, rel))
                break
    return filtered


def _default_subprocess_runner(
    suite: str,
    batch: list[str],
    repo_root: Path,
    pkg_dir: Path | None,
    extra_args: list[str],
    json_report_path: Path | None,
) -> int:
    if suite == "flutter":
        exe = shutil.which("flutter")
        if not exe:
            print("Error: 'flutter' executable not found on PATH.", file=sys.stderr)
            return 127
        cmd = [exe, "test"]
        if json_report_path is not None:
            cmd.extend(["--file-reporter", f"json:{json_report_path}"])
        cmd.extend(extra_args)
        cmd.extend(batch)
        proc = subprocess.run(cmd, cwd=str(repo_root), check=False)
        return proc.returncode

    if suite == "packages":
        assert pkg_dir is not None
        exe = shutil.which("dart")
        if not exe:
            print("Error: 'dart' executable not found on PATH.", file=sys.stderr)
            return 127
        rel_to_pkg = [
            (repo_root / rel).resolve().relative_to(pkg_dir.resolve()).as_posix()
            for rel in batch
        ]
        cmd = [exe, "test"]
        if json_report_path is not None:
            cmd.extend(["--file-reporter", f"json:{json_report_path}"])
        cmd.extend(extra_args)
        cmd.extend(rel_to_pkg)
        proc = subprocess.run(cmd, cwd=str(pkg_dir), check=False)
        return proc.returncode

    if suite == "python":
        # Run each python unittest file via `discover -s <parent> -p <filename>`
        # so directories without __init__.py (like test/tool/) work reliably on all OSes.
        assert len(batch) == 1
        test_path = repo_root / batch[0]
        cmd = [
            sys.executable,
            "-m",
            "unittest",
            "discover",
            "-s",
            str(test_path.parent),
            "-p",
            test_path.name,
        ]
        if extra_args:
            cmd.extend(extra_args)
        env = dict(os.environ)
        existing_py = env.get("PYTHONPATH", "")
        env["PYTHONPATH"] = (
            f"{repo_root}{os.pathsep}{existing_py}" if existing_py else str(repo_root)
        )
        proc = subprocess.run(cmd, cwd=str(repo_root), env=env, check=False)
        return proc.returncode

    raise ValueError(f"Unsupported suite: {suite}")


def _package_dir_for_test(test_rel: str, repo_root: Path) -> Path:
    for pkg_dir in PACKAGE_DIRS:
        prefix = pkg_dir.as_posix() + "/"
        if test_rel.startswith(prefix):
            return (repo_root / pkg_dir).resolve()
    raise ValueError(f"Test {test_rel} does not belong to a known workspace package.")


def cleanup_test_temp_dirs(
    temp_root: Path | None = None,
    *,
    stale_prefix_max_age_seconds: float = DEFAULT_STALE_PREFIX_MAX_AGE_SECONDS,
    now: float | None = None,
) -> int:
    """Best-effort cleanup of test worker temp directories and stale orphaned test dirs."""
    base = (temp_root or Path(tempfile.gettempdir())).resolve()
    removed = 0
    for dir_name in TEST_TEMP_DIR_NAMES:
        target = base / dir_name
        if not target.is_dir():
            continue
        try:
            children = list(target.iterdir())
        except OSError:
            continue
        for child in children:
            if child.is_dir() and child.name.startswith("proc_"):
                try:
                    shutil.rmtree(child)
                    removed += 1
                except OSError:
                    pass
        try:
            if not any(target.iterdir()):
                target.rmdir()
        except OSError:
            pass

    reference_now = time.time() if now is None else now
    try:
        top_entries = list(base.iterdir())
    except OSError:
        return removed

    for entry in top_entries:
        if entry.is_symlink() or not entry.is_dir():
            continue
        name = entry.name
        if name in TEST_TEMP_DIR_NAMES or not name.startswith(STALE_TEST_TEMP_PREFIXES):
            continue
        try:
            newest_mtime = entry.stat().st_mtime
            for child in entry.iterdir():
                try:
                    child_mtime = child.stat().st_mtime
                    if child_mtime > newest_mtime:
                        newest_mtime = child_mtime
                except OSError:
                    pass
        except OSError:
            continue
        age = reference_now - newest_mtime
        if age >= 0 and age >= stale_prefix_max_age_seconds:
            try:
                shutil.rmtree(entry)
                removed += 1
            except OSError:
                pass
    return removed


def main(
    argv: list[str] | None = None,
    repo_root: Path | None = None,
    runner_fn: Callable[
        [str, list[str], Path, Path | None, list[str], Path | None], int
    ] | None = None,
    cleanup_fn: Callable[[], int] | None = None,
    toolchain_versions: dict[str, str] | None = None,
    env: Mapping[str, str] | None = None,
) -> int:
    parser = argparse.ArgumentParser(
        description="Go-style cached test runner for PKScope (Flutter, Dart packages, Python tools)."
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="Optional test files or directories to run (default: all suites).",
    )
    parser.add_argument(
        "--suite",
        action="append",
        choices=["flutter", "packages", "python"],
        help="Select suite(s) to run (can be repeated). Default: all.",
    )
    parser.add_argument(
        "--no-cache",
        "--force",
        action="store_true",
        dest="no_cache",
        help="Bypass cache hits and re-run all selected tests.",
    )
    parser.add_argument(
        "--failed",
        action="store_true",
        help="Only re-run tests whose last cached status was 'failed'.",
    )
    parser.add_argument(
        "--why",
        metavar="TEST_FILE",
        help="Explain why a specific test file is cached or needs re-running.",
    )
    parser.add_argument(
        "--clear-cache",
        action="store_true",
        help="Delete the local test cache file and exit.",
    )
    parser.add_argument(
        "--concurrency",
        "-j",
        type=int,
        default=None,
        help="Forward --concurrency=<N> to flutter test / dart test.",
    )
    parser.add_argument(
        "--name",
        default=None,
        help="Filter tests by name regex (disables cache writes to prevent partial-run poisoning).",
    )
    parser.add_argument(
        "--verbose",
        "-v",
        action="store_true",
        help="Print each cached test file individually.",
    )

    args = parser.parse_args(argv)
    root = (repo_root or Path(__file__).resolve().parent.parent).resolve()
    cache_path = root / DEFAULT_CACHE_REL
    run_fn = runner_fn or _default_subprocess_runner
    active_cleanup_fn = (
        cleanup_fn
        if cleanup_fn is not None
        else (cleanup_test_temp_dirs if runner_fn is None else None)
    )

    if args.clear_cache:
        if cache_path.is_file():
            cache_path.unlink()
            print(f"Cleared test cache: {cache_path}")
        else:
            print(f"Test cache already absent: {cache_path}")
        return 0

    cache_data = load_cache(cache_path)
    tests_cache: dict[str, Any] = cache_data["tests"]
    file_hash_cache: dict[Path, str] = {}
    parsed_cache: dict[Path, tuple[list[str], set[Path]]] = {}
    allow_cache_write = args.name is None

    def _build_salts(active_suites: set[str]) -> dict[str, dict[str, Any]]:
        detected = (
            toolchain_versions
            if toolchain_versions is not None
            else detect_toolchain_versions(suites=active_suites)
        )
        salts: dict[str, dict[str, Any]] = {}
        for s in active_suites:
            if toolchain_versions is not None:
                suite_versions = detected
            else:
                allowed = _SUITE_TOOLCHAINS.get(s, {"python"})
                suite_versions = {k: v for k, v in detected.items() if k in allowed}
            salts[s] = build_env_salt(
                root,
                suite=s,
                toolchain_versions=suite_versions,
                env=env,
                file_hash_cache=file_hash_cache,
            )
        return salts

    if args.why:
        matches = discover_tests(root, suites=args.suite, path_filters=[args.why])
        if not matches:
            print(f"No test file matched '{args.why}'.", file=sys.stderr)
            return 1
        salt_by_suite = _build_salts({s for s, _ in matches})
        for suite, rel in matches:
            h, dep_hashes = compute_fingerprint(
                root / rel,
                root,
                suite=suite,
                env_salt=salt_by_suite[suite],
                file_hash_cache=file_hash_cache,
                parsed_cache=parsed_cache,
            )
            print(explain_cache_status(rel, h, dep_hashes, salt_by_suite[suite], cache_data))
        return 0

    selected = discover_tests(root, suites=args.suite, path_filters=args.paths or None)
    if not selected:
        print("No matching test files found.", file=sys.stderr)
        return 1

    cache_dirty = False
    if not args.paths and not args.suite and not args.failed and allow_cache_write:
        stale_keys = [k for k in list(tests_cache.keys()) if not (root / k).is_file()]
        for k in stale_keys:
            tests_cache.pop(k, None)
        if stale_keys:
            cache_dirty = True

    if args.failed:
        selected = [
            (s, rel)
            for s, rel in selected
            if isinstance(tests_cache.get(rel), dict) and tests_cache[rel].get("status") == "failed"
        ]
        if not selected:
            print("No previously failed tests to re-run.")
            return 0

    salt_by_suite = _build_salts({s for s, _ in selected})

    fingerprints: dict[str, tuple[str, dict[str, str]]] = {}
    cached_by_suite: dict[str, list[str]] = {"flutter": [], "packages": [], "python": []}
    dirty_by_suite: dict[str, list[str]] = {"flutter": [], "packages": [], "python": []}

    for suite, rel in selected:
        h, dep_hashes = compute_fingerprint(
            root / rel,
            root,
            suite=suite,
            env_salt=salt_by_suite[suite],
            file_hash_cache=file_hash_cache,
            parsed_cache=parsed_cache,
        )
        fingerprints[rel] = (h, dep_hashes)
        entry = tests_cache.get(rel)
        is_hit = (
            not args.failed
            and not args.no_cache
            and isinstance(entry, dict)
            and entry.get("status") == "passed"
            and entry.get("hash") == h
        )
        if is_hit:
            cached_by_suite[suite].append(rel)
            if args.verbose:
                print(f"ok  {rel} (cached)")
        else:
            dirty_by_suite[suite].append(rel)

    extra_dart_args: list[str] = []
    if args.concurrency is not None:
        extra_dart_args.append(f"--concurrency={args.concurrency}")
    if args.name is not None:
        extra_dart_args.extend(["--name", args.name])

    overall_exit = 0
    ran_dart_or_flutter = False

    def _record_result(suite: str, rel: str, status: str, duration_ms: int) -> None:
        if not allow_cache_write:
            return
        h, dep_hashes = fingerprints[rel]
        tests_cache[rel] = {
            "hash": h,
            "status": "passed" if status == "passed" else "failed",
            "suite": suite,
            "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "duration_ms": duration_ms,
            "deps": dep_hashes,
            "salt": salt_by_suite[suite],
        }

    try:
        for suite in ("packages", "python", "flutter"):
            if args.suite and suite not in args.suite:
                continue
            cached_list = cached_by_suite[suite]
            dirty_list = dirty_by_suite[suite]
            if not cached_list and not dirty_list:
                continue

            t0 = time.monotonic()
            passed_count = 0
            failed_count = 0

            if dirty_list:
                if suite == "flutter":
                    ran_dart_or_flutter = True
                    for batch in chunk_paths_for_cli(dirty_list):
                        with tempfile.NamedTemporaryFile(
                            prefix="pkscope_flutter_report_",
                            suffix=".json",
                            delete=False,
                        ) as tf:
                            report_path = Path(tf.name)
                        batch_t0 = time.monotonic()
                        try:
                            rc = run_fn("flutter", batch, root, None, extra_dart_args, report_path)
                            report_text = report_path.read_text(encoding="utf-8") if report_path.is_file() else ""
                        finally:
                            if report_path.is_file():
                                report_path.unlink()
                        batch_ms = int((time.monotonic() - batch_t0) * 1000)
                        parsed = parse_dart_json_report(report_text, root)

                        for rel in batch:
                            st = parsed.get(rel)
                            # Cache each suite that completed cleanly even if another suite in the batch failed.
                            if st == "passed":
                                passed_count += 1
                                _record_result(suite, rel, "passed", batch_ms)
                            else:
                                failed_count += 1
                                _record_result(suite, rel, "failed", batch_ms)
                        if rc != 0:
                            overall_exit = 1
                        if allow_cache_write:
                            save_cache_atomic(cache_path, cache_data)
                            cache_dirty = False

                elif suite == "packages":
                    ran_dart_or_flutter = True
                    by_pkg: dict[Path, list[str]] = {}
                    for rel in dirty_list:
                        pkg_dir = _package_dir_for_test(rel, root)
                        by_pkg.setdefault(pkg_dir, []).append(rel)

                    for pkg_dir, pkg_files in by_pkg.items():
                        for batch in chunk_paths_for_cli(pkg_files):
                            with tempfile.NamedTemporaryFile(
                                prefix="pkscope_dart_report_",
                                suffix=".json",
                                delete=False,
                            ) as tf:
                                report_path = Path(tf.name)
                            batch_t0 = time.monotonic()
                            try:
                                rc = run_fn("packages", batch, root, pkg_dir, extra_dart_args, report_path)
                                report_text = report_path.read_text(encoding="utf-8") if report_path.is_file() else ""
                            finally:
                                if report_path.is_file():
                                    report_path.unlink()
                            batch_ms = int((time.monotonic() - batch_t0) * 1000)
                            parsed = parse_dart_json_report(report_text, root, base_dir=pkg_dir)

                            for rel in batch:
                                st = parsed.get(rel)
                                if st == "passed":
                                    passed_count += 1
                                    _record_result(suite, rel, "passed", batch_ms)
                                else:
                                    failed_count += 1
                                    _record_result(suite, rel, "failed", batch_ms)
                            if rc != 0:
                                overall_exit = 1
                            if allow_cache_write:
                                save_cache_atomic(cache_path, cache_data)
                                cache_dirty = False

                elif suite == "python":
                    py_extra = ["-k", args.name] if args.name else []
                    for rel in dirty_list:
                        item_t0 = time.monotonic()
                        rc = run_fn("python", [rel], root, None, py_extra, None)
                        item_ms = int((time.monotonic() - item_t0) * 1000)
                        if rc == 0:
                            passed_count += 1
                            _record_result(suite, rel, "passed", item_ms)
                        else:
                            failed_count += 1
                            overall_exit = 1
                            _record_result(suite, rel, "failed", item_ms)
                        if allow_cache_write:
                            save_cache_atomic(cache_path, cache_data)
                            cache_dirty = False

            elapsed = time.monotonic() - t0
            cached_count = len(cached_list)
            ran_count = len(dirty_list)
            if ran_count == 0:
                print(f"[{suite}] {cached_count} cached, 0 ran (0.00s)")
            else:
                print(
                    f"[{suite}] {cached_count} cached, {ran_count} ran "
                    f"({passed_count} passed, {failed_count} failed) in {elapsed:.2f}s"
                )
    finally:
        if ran_dart_or_flutter and active_cleanup_fn is not None:
            try:
                active_cleanup_fn()
            except Exception:
                pass

    if cache_dirty and allow_cache_write:
        save_cache_atomic(cache_path, cache_data)

    return overall_exit


if __name__ == "__main__":
    sys.exit(main())
