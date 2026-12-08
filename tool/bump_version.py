#!/usr/bin/env python3
"""
PKScope Release & Version Bumping Utility
------------------------------------------
Automates updating version and build numbers in pubspec.yaml cleanly and safely.
Supports: patch, minor, major, explicit X.Y.Z (auto-increments +build), or explicit X.Y.Z+N.
Includes --dry-run preview and Git release recommendations.
"""

import os
import re
import sys
import argparse
import subprocess

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PUBSPEC_PATH = os.path.join(ROOT_DIR, "pubspec.yaml")
APP_IDENTITY_PATH = os.path.join(
    ROOT_DIR,
    "packages",
    "pkscope_core",
    "lib",
    "src",
    "identity",
    "app_identity.dart",
)
APPIMAGE_BUILDER_PATH = os.path.join(ROOT_DIR, "AppImageBuilder.yml")
WORKSPACE_PUBSPEC_PATHS = [
    os.path.join(ROOT_DIR, "packages", "pkscope_core", "pubspec.yaml"),
    os.path.join(ROOT_DIR, "packages", "pkscope_cli", "pubspec.yaml"),
    os.path.join(ROOT_DIR, "packages", "pkscope_tui", "pubspec.yaml"),
]

def parse_version(version_str: str) -> tuple[str, int]:
    """Parses '1.5.0+6' or '1.5.0' into ('1.5.0', 6)."""
    parts = version_str.strip().split('+')
    v_name = parts[0]
    build = int(parts[1]) if len(parts) > 1 and parts[1].isdigit() else 1
    return v_name, build

def calculate_next_version(v_name: str, build: int, target: str) -> str:
    """Calculates the next version string based on target (patch, minor, major, or explicit)."""
    semver_parts = [int(p) for p in re.findall(r'\d+', v_name)]
    while len(semver_parts) < 3:
        semver_parts.append(0)
    major, minor, patch = semver_parts[0], semver_parts[1], semver_parts[2]

    target_clean = target.lower().strip()
    next_build = build + 1

    if target_clean == "patch":
        return f"{major}.{minor}.{patch + 1}+{next_build}"
    elif target_clean == "minor":
        return f"{major}.{minor + 1}.0+{next_build}"
    elif target_clean == "major":
        return f"{major + 1}.0.0+{next_build}"
    elif target_clean == "beta":
        beta_match = re.search(r'-beta\.(\d+)', v_name, flags=re.IGNORECASE)
        if beta_match:
            current_beta_num = int(beta_match.group(1))
            base_v = v_name.split('-beta')[0]
            return f"{base_v}-beta.{current_beta_num + 1}+{next_build}"
        else:
            return f"{major}.{minor + 1}.0-beta.1+{next_build}"
    elif "+" in target:
        explicit_parts = target.split("+")
        return f"{explicit_parts[0]}+{int(explicit_parts[1])}"
    else:
        # User specified version like '1.6.0', keep auto-incremented build number
        return f"{target.strip()}+{next_build}"

def update_pubspec_content(content: str, new_version: str) -> str:
    """Replaces the version line in pubspec.yaml content."""
    pattern = r'(^version:\s*)([^\r\n]+)'
    if not re.search(pattern, content, flags=re.MULTILINE):
        raise ValueError("Could not find 'version: ...' line in pubspec.yaml")
    return re.sub(pattern, rf'\g<1>{new_version}', content, flags=re.MULTILINE)

def update_app_identity_version(content: str, new_version_name: str) -> str:
    """Replaces AppIdentity.appVersion in app_identity.dart content."""
    pattern = r"(static const String appVersion\s*=\s*')([^']+)(';)"
    if not re.search(pattern, content):
        raise ValueError("Could not find 'appVersion' constant in app_identity.dart")
    return re.sub(pattern, rf"\g<1>{new_version_name}\g<3>", content, count=1)

def update_appimage_version(content: str, new_version_name: str) -> str:
    """Replaces AppDir.app_info.version in AppImageBuilder.yml content."""
    pattern = r"(\n[ \t]+version:\s*['\"])([^'\"]+)(['\"])"
    if not re.search(pattern, content):
        raise ValueError("Could not find indented app_info 'version' field in AppImageBuilder.yml")
    return re.sub(pattern, rf"\g<1>{new_version_name}\g<3>", content, count=1)

def sync_workspace_pubspecs(new_version_name: str, paths: list[str] | None = None) -> list[str]:
    """Updates the semantic version in workspace package pubspec.yaml files."""
    target_paths = WORKSPACE_PUBSPEC_PATHS if paths is None else paths
    updated: list[str] = []
    for pkg_pubspec in target_paths:
        if not os.path.exists(pkg_pubspec):
            continue
        with open(pkg_pubspec, "r", encoding="utf-8") as f:
            pkg_content = f.read()
        new_pkg_content = update_pubspec_content(pkg_content, new_version_name)
        with open(pkg_pubspec, "w", encoding="utf-8") as f:
            f.write(new_pkg_content)
        updated.append(pkg_pubspec)
    return updated

def get_current_pubspec_version(pubspec_path: str = PUBSPEC_PATH) -> str:
    """Reads the current version from pubspec.yaml."""
    with open(pubspec_path, "r", encoding="utf-8") as f:
        content = f.read()
    match = re.search(r'^version:\s*([^\r\n]+)', content, flags=re.MULTILINE)
    if not match:
        raise ValueError(f"No version found in {pubspec_path}")
    return match.group(1).strip()

def main():
    parser = argparse.ArgumentParser(description="PKScope Release Version Bumper")
    parser.add_argument(
        "target",
        nargs="?",
        default=None,
        help="Target bump: 'patch', 'minor', 'major', or specific version (e.g. '1.6.0' or '1.6.0+7')"
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Simulate the version change without modifying pubspec.yaml"
    )
    parser.add_argument(
        "--build",
        type=int,
        default=None,
        help="Explicit build number (override default auto-increment)"
    )
    parser.add_argument(
        "--commit",
        action="store_true",
        help="Automatically create a git commit after updating pubspec.yaml"
    )
    parser.add_argument(
        "--tag",
        action="store_true",
        help="Automatically create an annotated git tag after updating pubspec.yaml"
    )

    args = parser.parse_args()

    current_ver = get_current_pubspec_version()
    v_name, build = parse_version(current_ver)

    if not args.target:
        print("=" * 60)
        print("  PKScope Version Bumper")
        print("=" * 60)
        print(f"Aktuelle Version in pubspec.yaml: {current_ver} (Name: {v_name}, Build: {build})\n")
        print("Mögliche Optionen für den nächsten Release:")
        print(f"  • patch: {calculate_next_version(v_name, build, 'patch')}")
        print(f"  • minor: {calculate_next_version(v_name, build, 'minor')}")
        print(f"  • major: {calculate_next_version(v_name, build, 'major')}")
        print(f"  • beta:  {calculate_next_version(v_name, build, 'beta')}")
        print(f"  • explizit: python tool/bump_version.py 1.7.0-beta.1")
        print("\nBeispiel-Aufruf:")
        print("  python tool/bump_version.py 1.6.0 --dry-run")
        print("  python tool/bump_version.py 1.6.0")
        print("  python tool/bump_version.py 1.6.0 --commit --tag")
        return

    new_ver = calculate_next_version(v_name, build, args.target)
    new_v_name, new_build = parse_version(new_ver)
    if args.build is not None:
        new_build = args.build
        new_ver = f"{new_v_name}+{new_build}"

    print(f"Bumping Version: {current_ver} -> {new_ver}")

    if args.dry_run:
        print("[DRY-RUN] Es wurden keine Dateien geändert.")
        print(f"Würde aktualisieren: {PUBSPEC_PATH} -> {new_ver}")
        if os.path.exists(APP_IDENTITY_PATH):
            print(f"Würde aktualisieren: {APP_IDENTITY_PATH} -> {new_v_name}")
        if os.path.exists(APPIMAGE_BUILDER_PATH):
            print(f"Würde aktualisieren: {APPIMAGE_BUILDER_PATH} -> {new_v_name}")
        for pkg_pubspec in WORKSPACE_PUBSPEC_PATHS:
            if os.path.exists(pkg_pubspec):
                print(f"Würde aktualisieren: {pkg_pubspec} -> {new_v_name}")
        print("Vorgeschlagener Git-Commit:")
        print(f'  git commit -am "chore(release): bump version to {new_ver}"')
        print(f'  git tag -a v{new_v_name} -m "Release v{new_v_name}"')
        return

    # Read and update pubspec.yaml
    with open(PUBSPEC_PATH, "r", encoding="utf-8") as f:
        content = f.read()

    new_content = update_pubspec_content(content, new_ver)

    with open(PUBSPEC_PATH, "w", encoding="utf-8") as f:
        f.write(new_content)

    print(f"Erfolgreich aktualisiert: {PUBSPEC_PATH}")

    updated_files = [PUBSPEC_PATH]
    if os.path.exists(APP_IDENTITY_PATH):
        with open(APP_IDENTITY_PATH, "r", encoding="utf-8") as f:
            identity_content = f.read()
        new_identity_content = update_app_identity_version(identity_content, new_v_name)
        with open(APP_IDENTITY_PATH, "w", encoding="utf-8") as f:
            f.write(new_identity_content)
        print(f"Erfolgreich aktualisiert: {APP_IDENTITY_PATH}")
        updated_files.append(APP_IDENTITY_PATH)

    if os.path.exists(APPIMAGE_BUILDER_PATH):
        with open(APPIMAGE_BUILDER_PATH, "r", encoding="utf-8") as f:
            appimage_content = f.read()
        new_appimage_content = update_appimage_version(appimage_content, new_v_name)
        with open(APPIMAGE_BUILDER_PATH, "w", encoding="utf-8") as f:
            f.write(new_appimage_content)
        print(f"Erfolgreich aktualisiert: {APPIMAGE_BUILDER_PATH}")
        updated_files.append(APPIMAGE_BUILDER_PATH)

    for pkg_pubspec in sync_workspace_pubspecs(new_v_name):
        print(f"Erfolgreich aktualisiert: {pkg_pubspec}")
        updated_files.append(pkg_pubspec)

    commit_msg = f"chore(release): bump version to {new_ver}"
    tag_name = f"v{new_v_name}"

    if args.commit:
        try:
            subprocess.run(["git", "add", *updated_files], check=True)
            subprocess.run(["git", "commit", "-m", commit_msg], check=True)
            print(f"Git-Commit erfolgreich erstellt: '{commit_msg}'")
        except subprocess.CalledProcessError as e:
            print(f"Fehler beim Git-Commit: {e}", file=sys.stderr)
            return

    if args.tag:
        try:
            subprocess.run(["git", "tag", "-a", tag_name, "-m", f"Release {tag_name}"], check=True)
            print(f"Git-Tag erfolgreich erstellt: '{tag_name}'")
        except subprocess.CalledProcessError as e:
            print(f"Fehler beim Erstellen des Git-Tags: {e}", file=sys.stderr)
            return

    if not args.commit:
        print("\nEmpfohlene nächste Git-Schritte:")
        print(f'  git commit -am "{commit_msg}"')
        if not args.tag:
            print(f'  git tag -a {tag_name} -m "Release {tag_name}"')

if __name__ == "__main__":
    main()
