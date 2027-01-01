#!/usr/bin/env python3
"""Cross-platform runner for tool/test_pkscope_tracker.lua.

Prefers a native Lua binary (lua5.4, lua54, lua5.3, lua, luajit) when on PATH,
and falls back to Python's `lupa` package (Lua 5.4 / default LuaRuntime).
"""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
TEST_SCRIPT = REPO_ROOT / "tool" / "test_pkscope_tracker.lua"


def find_native_lua() -> str | None:
    for candidate in ("lua5.4", "lua54", "lua5.3", "lua53", "lua", "luajit"):
        found = shutil.which(candidate)
        if found:
            return found
    return None


def run_with_native_lua(lua_bin: str) -> int:
    print(f"Running {TEST_SCRIPT.relative_to(REPO_ROOT)} with {lua_bin}...")
    result = subprocess.run([lua_bin, str(TEST_SCRIPT)], cwd=REPO_ROOT, check=False)
    return result.returncode


def run_with_lupa() -> int:
    try:
        import lupa  # type: ignore[import-not-found]
    except ImportError:
        print(
            "ERROR: No native Lua interpreter found on PATH and Python package "
            "'lupa' is not installed.\n"
            "Install Lua 5.4 or run: python -m pip install lupa",
            file=sys.stderr,
        )
        return 2

    runtime_name = "lupa.LuaRuntime"
    try:
        from lupa import lua54  # type: ignore[import-not-found]

        lua = lua54.LuaRuntime(unpack_returned_tuples=True)
        runtime_name = "lupa.lua54"
    except Exception:
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)

    print(f"Running {TEST_SCRIPT.relative_to(REPO_ROOT)} with {runtime_name}...")
    code = TEST_SCRIPT.read_text(encoding="utf-8")
    try:
        lua.execute(code)
    except Exception as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    return 0


def main() -> int:
    if not TEST_SCRIPT.exists():
        print(f"ERROR: Missing test script: {TEST_SCRIPT}", file=sys.stderr)
        return 2

    lua_bin = find_native_lua()
    if lua_bin:
        return run_with_native_lua(lua_bin)
    return run_with_lupa()


if __name__ == "__main__":
    raise SystemExit(main())
