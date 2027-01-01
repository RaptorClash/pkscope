import re
import unittest
from pathlib import Path

import yaml

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
WORKFLOWS_DIR = REPO_ROOT / ".github" / "workflows"
DEPLOY_WORKFLOW = WORKFLOWS_DIR / "deploy.yml"
RELEASE_WORKFLOW = WORKFLOWS_DIR / "release.yml"
AUTO_UPDATE_DB_WORKFLOW = WORKFLOWS_DIR / "auto-update-db.yml"
CI_WORKFLOW = WORKFLOWS_DIR / "ci.yml"
SYNC_WIKI_WORKFLOW = WORKFLOWS_DIR / "sync-wiki.yml"
APPIMAGE_BUILDER = REPO_ROOT / "AppImageBuilder.yml"

PINNED_ACTION_RE = re.compile(
    r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)?@[0-9a-f]{40}\s+#\s+v\d"
)


def _extract_job_block(workflow_text: str, job_name: str) -> str:
    """Extracts the YAML block for a top-level job under `jobs:`."""
    pattern = rf"(?ms)^  {re.escape(job_name)}:\s*\n(.*?)(?=^  [A-Za-z0-9_-]+:\s*$|\Z)"
    match = re.search(pattern, workflow_text)
    if not match:
        raise AssertionError(f"Job '{job_name}' not found in workflow")
    return match.group(0)


class TestReleaseWorkflows(unittest.TestCase):
    def test_deploy_workflow_supports_workflow_call_and_dispatch(self):
        content = DEPLOY_WORKFLOW.read_text(encoding="utf-8")

        on_block_match = re.search(r"(?ms)^on:\s*\n(.*?)(?=^\S|\Z)", content)
        self.assertIsNotNone(on_block_match, "Missing 'on:' block in deploy.yml")
        on_block = on_block_match.group(1)

        self.assertRegex(on_block, r"(?m)^  workflow_call:\s*$")
        self.assertRegex(on_block, r"(?m)^  workflow_dispatch:\s*$")

    def test_deploy_workflow_uses_stable_flutter_and_pkscope_pages(self):
        content = DEPLOY_WORKFLOW.read_text(encoding="utf-8")

        self.assertIn("channel: 'stable'", content)
        self.assertIn("cache: true", content)
        self.assertNotIn("flutter-version: '3.x'", content)
        self.assertIn('flutter build web --base-href "/pkscope/"', content)
        self.assertIn("peaceiris/actions-gh-pages@", content)
        self.assertIn("publish_dir: ./build/web", content)

    def test_release_workflow_exports_is_prerelease_from_publish_release(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        publish_job = _extract_job_block(content, "publish-release")

        self.assertRegex(publish_job, r"(?m)^    outputs:\s*$")
        self.assertIn(
            "is_prerelease: ${{ steps.release_meta.outputs.is_prerelease }}",
            publish_job,
        )

    def test_release_workflow_calls_deploy_web_for_stable_releases(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        deploy_job = _extract_job_block(content, "deploy-web")

        self.assertIn("needs: [check-release-needed, publish-release]", deploy_job)
        self.assertIn("needs.check-release-needed.outputs.should_release == 'true'", deploy_job)
        self.assertIn("needs.publish-release.outputs.is_prerelease != 'true'", deploy_job)
        self.assertIn("uses: ./.github/workflows/deploy.yml", deploy_job)
        self.assertIn("secrets: inherit", deploy_job)

    def test_release_workflow_android_uses_java_21(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        android_job = _extract_job_block(content, "build-android")

        self.assertIn("java-version: '21'", android_job)
        self.assertNotIn("java-version: '17'", android_job)

    def test_release_workflow_linux_installs_gstreamer_dev_packages(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        linux_job = _extract_job_block(content, "build-linux")

        self.assertIn("libunwind-dev", linux_job)
        self.assertIn("libgstreamer1.0-dev", linux_job)
        self.assertIn("libgstreamer-plugins-base1.0-dev", linux_job)

    def test_appimage_builder_includes_gstreamer_runtime(self):
        content = APPIMAGE_BUILDER.read_text(encoding="utf-8")

        self.assertIn("libgstreamer1.0-0", content)
        self.assertIn("libgstreamer-plugins-base1.0-0", content)

    def test_release_workflow_triggers_dry_run_on_pull_requests_and_dispatch(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        on_block_match = re.search(r"(?ms)^on:\s*\n(.*?)(?=^\S|\Z)", content)
        self.assertIsNotNone(on_block_match, "Missing 'on:' block in release.yml")
        on_block = on_block_match.group(1)

        self.assertRegex(on_block, r"(?m)^  pull_request:\s*$")
        self.assertIn("main", on_block)
        self.assertIn("release/**", on_block)
        self.assertRegex(on_block, r"(?m)^      dry_run:\s*$")

        gate_job = _extract_job_block(content, "check-release-needed")
        self.assertIn("is_dry_run: ${{ steps.gate.outputs.is_dry_run }}", gate_job)

    def test_release_workflow_linux_appimage_build_is_strict(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        linux_job = _extract_job_block(content, "build-linux")

        appimage_match = re.search(
            r"(?ms)^      - name: Build AppImage\s*\n(.*?)(?=^      - name: |\Z)",
            linux_job,
        )
        self.assertIsNotNone(appimage_match, "Missing 'Build AppImage' step in build-linux")
        appimage_step = appimage_match.group(1)

        self.assertNotIn("continue-on-error: true", appimage_step)
        self.assertNotIn("|| true", appimage_step)
        self.assertIn("PKScope-x86_64.AppImage", appimage_step)

    def test_release_workflow_publish_and_web_respect_dry_run_and_run_ota_db_dry_run(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")

        publish_job = _extract_job_block(content, "publish-release")
        self.assertIn("needs.check-release-needed.outputs.is_dry_run != 'true'", publish_job)
        self.assertIn("softprops/action-gh-release@", publish_job)

        deploy_job = _extract_job_block(content, "deploy-web")
        self.assertIn("needs.check-release-needed.outputs.is_dry_run == 'true'", deploy_job)
        self.assertIn("dry_run: ${{ needs.check-release-needed.outputs.is_dry_run == 'true' }}", deploy_job)

        ota_dry_run_job = _extract_job_block(content, "dry-run-ota-db")
        self.assertIn("needs.check-release-needed.outputs.is_dry_run == 'true'", ota_dry_run_job)
        self.assertIn("uses: ./.github/workflows/auto-update-db.yml", ota_dry_run_job)
        self.assertIn("dry_run: true", ota_dry_run_job)

    def test_deploy_workflow_supports_dry_run_without_gh_pages_push(self):
        content = DEPLOY_WORKFLOW.read_text(encoding="utf-8")
        on_block_match = re.search(r"(?ms)^on:\s*\n(.*?)(?=^\S|\Z)", content)
        self.assertIsNotNone(on_block_match, "Missing 'on:' block in deploy.yml")
        on_block = on_block_match.group(1)

        self.assertRegex(on_block, r"(?m)^      dry_run:\s*$")
        self.assertIn("if: inputs.dry_run != true", content)
        self.assertIn("actions/upload-artifact@", content)
        self.assertIn("retention-days: 2", content)

    def test_auto_update_db_workflow_supports_dry_run_and_runs_scraper_tests(self):
        content = AUTO_UPDATE_DB_WORKFLOW.read_text(encoding="utf-8")
        on_block_match = re.search(r"(?ms)^on:\s*\n(.*?)(?=^\S|\Z)", content)
        self.assertIsNotNone(on_block_match, "Missing 'on:' block in auto-update-db.yml")
        on_block = on_block_match.group(1)

        self.assertRegex(on_block, r"(?m)^  workflow_call:\s*$")
        self.assertRegex(on_block, r"(?m)^      dry_run:\s*$")
        self.assertIn("python -m unittest tool/data_pipeline/test_scrape_shiny_locks.py", content)
        self.assertIn("python -m unittest tool/data_pipeline/test_update_location_languages.py", content)
        self.assertIn("python -m unittest tool/data_pipeline/test_pipeline_hygiene.py", content)
        self.assertIn("python -m unittest tool/data_pipeline/test_run_pipeline.py", content)
        self.assertIn("python -m unittest tool/data_pipeline/test_update_evolutions_db.py", content)
        self.assertIn("inputs.dry_run != true", content)
        self.assertIn("actions/upload-artifact@", content)
        self.assertIn("retention-days: 2", content)

    def test_release_workflow_windows_ensures_unzip_for_flutter_setup(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        windows_job = _extract_job_block(content, "build-windows")

        unzip_idx = windows_job.find("choco install unzip")
        flutter_idx = windows_job.find("subosito/flutter-action@")
        self.assertNotEqual(unzip_idx, -1, "Missing choco install unzip fallback in build-windows")
        self.assertNotEqual(flutter_idx, -1, "Missing subosito/flutter-action@ in build-windows")
        self.assertLess(unzip_idx, flutter_idx, "unzip check/install must run before Set up Flutter")

    def test_release_workflow_exports_tag_name_from_publish_release(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        publish_job = _extract_job_block(content, "publish-release")

        self.assertIn(
            "tag_name: ${{ steps.release_meta.outputs.tag_name }}",
            publish_job,
        )

    def test_release_workflow_closes_release_issues_for_stable_releases(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        close_job = _extract_job_block(content, "close-release-issues")

        self.assertIn("needs: [check-release-needed, publish-release]", close_job)
        self.assertIn("needs.check-release-needed.outputs.should_release == 'true'", close_job)
        self.assertIn("needs.check-release-needed.outputs.is_dry_run != 'true'", close_job)
        self.assertIn("needs.publish-release.outputs.is_prerelease != 'true'", close_job)
        self.assertIn("issues: write", close_job)
        self.assertIn("python3 tool/close_release_issues.py", close_job)
        self.assertIn("GITHUB_REPOSITORY: ${{ github.repository }}", close_job)
        self.assertIn("RELEASE_TAG: ${{ needs.publish-release.outputs.tag_name }}", close_job)
        self.assertIn('--repo "$GITHUB_REPOSITORY"', close_job)
        self.assertIn('--tag "$RELEASE_TAG"', close_job)

    def test_ci_workflow_uses_cached_test_runner_and_forces_no_cache_on_main(self):
        content = CI_WORKFLOW.read_text(encoding="utf-8")
        analyze_job = _extract_job_block(content, "analyze-and-test")

        self.assertIn("actions/cache/restore@", analyze_job)
        self.assertIn("actions/cache/save@", analyze_job)
        self.assertIn("if: always()", analyze_job)
        self.assertIn("github.head_ref", analyze_job)
        self.assertIn("github.base_ref", analyze_job)
        self.assertIn(".dart_tool/pkscope_test_cache.json", analyze_job)
        self.assertIn("python3 tool/test_cached.py", analyze_job)
        self.assertIn("--no-cache", analyze_job)
        self.assertIn("refs/heads/main", analyze_job)

    def test_all_workflows_are_valid_yaml(self):
        workflows = sorted(WORKFLOWS_DIR.glob("*.yml"))
        self.assertGreaterEqual(len(workflows), 7)
        for wf in workflows:
            with self.subTest(workflow=wf.name):
                parsed = yaml.safe_load(wf.read_text(encoding="utf-8"))
                self.assertIsInstance(parsed, dict)
                self.assertIn("jobs", parsed)

    def test_all_workflows_pin_external_actions_to_full_commit_sha(self):
        workflows = sorted(WORKFLOWS_DIR.glob("*.yml"))
        self.assertGreaterEqual(len(workflows), 7)
        for wf in workflows:
            for lineno, line in enumerate(wf.read_text(encoding="utf-8").splitlines(), start=1):
                match = re.match(r"^\s*(?:-\s*)?uses:\s*(.+?)\s*$", line)
                if not match:
                    continue
                target = match.group(1).strip()
                if target.startswith("./"):
                    continue
                with self.subTest(workflow=wf.name, line=lineno, uses=target):
                    self.assertRegex(
                        target,
                        PINNED_ACTION_RE,
                        f"{wf.name}:{lineno} uses unpinned action '{target}'",
                    )

    def test_all_workflows_forbid_expression_interpolation_in_run_blocks(self):
        workflows = sorted(WORKFLOWS_DIR.glob("*.yml"))
        self.assertGreaterEqual(len(workflows), 7)
        for wf in workflows:
            parsed = yaml.safe_load(wf.read_text(encoding="utf-8"))
            jobs = parsed.get("jobs", {})
            for job_name, job in jobs.items():
                for step in job.get("steps", []) or []:
                    run_script = step.get("run")
                    if not isinstance(run_script, str):
                        continue
                    with self.subTest(workflow=wf.name, job=job_name, step=step.get("name")):
                        self.assertNotIn(
                            "${{",
                            run_script,
                            f"{wf.name} ({job_name} / {step.get('name')}) interpolates expression directly in run:",
                        )

    def test_ci_workflow_has_least_privilege_permissions_and_concurrency(self):
        parsed = yaml.safe_load(CI_WORKFLOW.read_text(encoding="utf-8"))
        self.assertEqual(parsed.get("permissions"), {"contents": "read"})
        concurrency = parsed.get("concurrency")
        self.assertIsInstance(concurrency, dict)
        self.assertIn("group", concurrency)
        cancel = str(concurrency.get("cancel-in-progress", ""))
        self.assertIn("refs/heads/main", cancel)
        self.assertIn("refs/heads/master", cancel)

        steps = {s["name"]: s for s in parsed["jobs"]["analyze-and-test"]["steps"]}
        cache_env = steps["Compute Test Cache Keys"].get("env", {})
        for key in ("RUNNER_OS", "REF_NAME", "GITHUB_SHA_VAL", "HEAD_REF", "BASE_REF"):
            self.assertIn(key, cache_env)
        test_step = next(
            s for name, s in steps.items() if name.startswith("Run Cached Test Suite")
        )
        test_env = test_step.get("env", {})
        for key in ("GITHUB_REF_VAL", "EVENT_NAME", "BASE_REF"):
            self.assertIn(key, test_env)

    def test_release_workflow_scopes_write_permissions_and_pins_appimage_builder(self):
        parsed = yaml.safe_load(RELEASE_WORKFLOW.read_text(encoding="utf-8"))
        self.assertEqual(parsed.get("permissions"), {"contents": "read"})

        jobs = parsed["jobs"]
        for read_only_job in ("check-release-needed", "build-android", "build-windows", "build-linux"):
            with self.subTest(read_only_job=read_only_job):
                perms = jobs[read_only_job].get("permissions", {})
                self.assertNotEqual(perms.get("contents"), "write")

        for write_job in ("publish-release", "deploy-web", "dry-run-ota-db"):
            with self.subTest(write_job=write_job):
                self.assertEqual(jobs[write_job].get("permissions", {}).get("contents"), "write")

        close_perms = jobs["close-release-issues"].get("permissions", {})
        self.assertEqual(close_perms.get("contents"), "read")
        self.assertEqual(close_perms.get("issues"), "write")

        linux_text = _extract_job_block(RELEASE_WORKFLOW.read_text(encoding="utf-8"), "build-linux")
        self.assertIn('appimage-builder==1.1.0', linux_text)

        self.assertIn(
            "artifact_version",
            jobs["check-release-needed"].get("outputs", {}),
        )
        for build_job in ("build-android", "build-windows", "build-linux"):
            with self.subTest(artifact_consumer=build_job):
                step_envs = [
                    step.get("env", {})
                    for step in jobs[build_job].get("steps", [])
                    if isinstance(step.get("env"), dict)
                ]
                self.assertTrue(
                    any("ARTIFACT_VERSION" in env for env in step_envs),
                    f"{build_job} must consume ARTIFACT_VERSION via env:",
                )

        publish_steps = {s["name"]: s for s in jobs["publish-release"]["steps"]}
        verify_step = publish_steps["Verify Built Release Artifacts & Metadata"]
        self.assertIn("ARTIFACT_VERSION", verify_step.get("env", {}))
        self.assertIn("IS_PRERELEASE", verify_step.get("env", {}))
        verify_run = verify_step["run"]
        for expected_file in (
            "release_assets/PKScope_V${ARTIFACT_VERSION}.apk",
            "release_assets/PKScope_V${ARTIFACT_VERSION}_Windows.zip",
            "release_assets/PKScope_CLI_TUI_V${ARTIFACT_VERSION}_Windows.zip",
            "release_assets/PKScope_V${ARTIFACT_VERSION}.tar.gz",
            "release_assets/PKScope_CLI_TUI_V${ARTIFACT_VERSION}_Linux.tar.gz",
            "release_assets/PKScope_V${ARTIFACT_VERSION}.AppImage",
        ):
            self.assertIn(expected_file, verify_run)

    def test_deploy_workflow_has_concurrency_guard(self):
        parsed = yaml.safe_load(DEPLOY_WORKFLOW.read_text(encoding="utf-8"))
        concurrency = parsed.get("concurrency")
        self.assertIsInstance(concurrency, dict)
        self.assertIn("deploy-pages-", str(concurrency.get("group", "")))
        self.assertEqual(
            concurrency.get("cancel-in-progress"),
            "${{ inputs.dry_run == true }}",
        )

    def test_sync_wiki_workflow_uses_gh_auth_setup_git_without_token_in_url(self):
        raw = SYNC_WIKI_WORKFLOW.read_text(encoding="utf-8")
        self.assertNotIn("x-access-token:", raw)
        parsed = yaml.safe_load(raw)
        steps = {s["name"]: s for s in parsed["jobs"]["sync-wiki"]["steps"]}

        clone_step = steps["Clone Wiki repository"]
        self.assertEqual(clone_step.get("env", {}).get("GH_TOKEN"), "${{ secrets.GITHUB_TOKEN }}")
        self.assertIn("GITHUB_REPOSITORY", clone_step.get("env", {}))
        self.assertIn("gh auth setup-git", clone_step["run"])
        self.assertNotIn("secrets.GITHUB_TOKEN", clone_step["run"])

        push_step = steps["Commit and push Wiki changes"]
        self.assertEqual(push_step.get("env", {}).get("GH_TOKEN"), "${{ secrets.GITHUB_TOKEN }}")

    def test_auto_update_db_workflow_caches_web_downloads_with_pinned_actions(self):
        raw = AUTO_UPDATE_DB_WORKFLOW.read_text(encoding="utf-8")
        parsed = yaml.safe_load(raw)
        steps = parsed["jobs"]["build-and-publish-db"]["steps"]
        names = [s.get("name", "") for s in steps]

        restore_step = next(
            (s for s in steps if s.get("name") == "Restore Pipeline Web Cache"),
            None,
        )
        save_step = next(
            (s for s in steps if s.get("name") == "Save Pipeline Web Cache"),
            None,
        )
        self.assertIsNotNone(restore_step, "Missing 'Restore Pipeline Web Cache' step")
        self.assertIsNotNone(save_step, "Missing 'Save Pipeline Web Cache' step")

        self.assertEqual(
            restore_step["uses"],
            "actions/cache/restore@0057852bfaa89a56745cba8c7296529d2fc39830",
        )
        self.assertEqual(
            save_step["uses"],
            "actions/cache/save@0057852bfaa89a56745cba8c7296529d2fc39830",
        )
        self.assertEqual(restore_step["with"]["path"], "tool/data_pipeline/cache/web")
        self.assertEqual(save_step["with"]["path"], "tool/data_pipeline/cache/web")
        self.assertTrue(save_step.get("continue-on-error"))

        update_idx = names.index("Update External Data & Submodules")
        self.assertLess(names.index("Restore Pipeline Web Cache"), update_idx)
        self.assertGreater(names.index("Save Pipeline Web Cache"), update_idx)


if __name__ == "__main__":
    unittest.main()
