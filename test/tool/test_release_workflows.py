import re
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
DEPLOY_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "deploy.yml"
RELEASE_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "release.yml"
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


if __name__ == "__main__":
    unittest.main()
