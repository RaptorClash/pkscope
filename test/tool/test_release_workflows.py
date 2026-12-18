import re
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
DEPLOY_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "deploy.yml"
RELEASE_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "release.yml"
AUTO_UPDATE_DB_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "auto-update-db.yml"
CI_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "ci.yml"
APPIMAGE_BUILDER = REPO_ROOT / "AppImageBuilder.yml"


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
        self.assertIn("peaceiris/actions-gh-pages@v4", content)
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
        self.assertIn("softprops/action-gh-release@v2", publish_job)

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
        self.assertIn("actions/upload-artifact@v4", content)
        self.assertIn("retention-days: 2", content)

    def test_auto_update_db_workflow_supports_dry_run_and_runs_scraper_tests(self):
        content = AUTO_UPDATE_DB_WORKFLOW.read_text(encoding="utf-8")
        on_block_match = re.search(r"(?ms)^on:\s*\n(.*?)(?=^\S|\Z)", content)
        self.assertIsNotNone(on_block_match, "Missing 'on:' block in auto-update-db.yml")
        on_block = on_block_match.group(1)

        self.assertRegex(on_block, r"(?m)^  workflow_call:\s*$")
        self.assertRegex(on_block, r"(?m)^      dry_run:\s*$")
        self.assertIn("python -m unittest tool/data_pipeline/test_scrape_shiny_locks.py", content)
        self.assertIn("inputs.dry_run != true", content)
        self.assertIn("actions/upload-artifact@v4", content)
        self.assertIn("retention-days: 2", content)

    def test_release_workflow_windows_ensures_unzip_for_flutter_setup(self):
        content = RELEASE_WORKFLOW.read_text(encoding="utf-8")
        windows_job = _extract_job_block(content, "build-windows")

        unzip_idx = windows_job.find("choco install unzip")
        flutter_idx = windows_job.find("subosito/flutter-action@v2")
        self.assertNotEqual(unzip_idx, -1, "Missing choco install unzip fallback in build-windows")
        self.assertNotEqual(flutter_idx, -1, "Missing subosito/flutter-action@v2 in build-windows")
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
        self.assertIn('--repo "${{ github.repository }}"', close_job)
        self.assertIn('--tag "${{ needs.publish-release.outputs.tag_name }}"', close_job)

    def test_ci_workflow_uses_cached_test_runner_and_forces_no_cache_on_main(self):
        content = CI_WORKFLOW.read_text(encoding="utf-8")
        analyze_job = _extract_job_block(content, "analyze-and-test")

        self.assertIn("actions/cache/restore@v4", analyze_job)
        self.assertIn("actions/cache/save@v4", analyze_job)
        self.assertIn("if: always()", analyze_job)
        self.assertIn("github.head_ref", analyze_job)
        self.assertIn("github.base_ref", analyze_job)
        self.assertIn(".dart_tool/pkscope_test_cache.json", analyze_job)
        self.assertIn("python3 tool/test_cached.py", analyze_job)
        self.assertIn("--no-cache", analyze_job)
        self.assertIn("refs/heads/main", analyze_job)


if __name__ == "__main__":
    unittest.main()
