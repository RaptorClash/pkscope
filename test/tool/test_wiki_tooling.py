import http.client
import json
import re
import shutil
import subprocess
import sys
import threading
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
TOOL_DIR = REPO_ROOT / "tool"
WIKI_DIR = REPO_ROOT / "docs" / "wiki"
SCREENSHOTS_DIR = REPO_ROOT / "docs" / "screenshots"
BRANCH_FLOW_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "enforce-branch-flow.yml"
CI_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "ci.yml"
SYNC_WIKI_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "sync-wiki.yml"

EXPECTED_PAGES = [
    "Home",
    "Installation-and-Setup",
    "Living-Dex-and-Boxes",
    "Shiny-Hunting-and-Calculators",
    "Live-Tracking-OCR-and-Lua",
    "CLI-TUI-and-Local-API",
    "Backup-and-Cloud-Sync",
    "FAQ-and-Troubleshooting",
    "Contributing-and-Architecture",
]

RAW_SCREENSHOT_PREFIX = (
    "https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/"
)


def _strip_code_segments(markdown_text: str) -> str:
    """Removes fenced code blocks and inline code spans before scanning links."""
    without_fences = re.sub(r"(?ms)^```.*?^```\s*$", "", markdown_text)
    return re.sub(r"`[^`\n]+`", "", without_fences)


def _extract_branch_flow_script(workflow_text: str) -> str:
    """Extracts the JavaScript validation functions from enforce-branch-flow.yml."""
    match = re.search(
        r"(?ms)^\s*const WORK_BRANCH_REGEX =.*?(?=^\s*const pr = context\.payload\.pull_request;)",
        workflow_text,
    )
    if not match:
        raise AssertionError("Could not locate branch-flow validation functions in workflow")
    return match.group(0)


class TestWikiWorkflowContracts(unittest.TestCase):
    def test_enforce_branch_flow_allows_docs_branches_to_main(self):
        content = BRANCH_FLOW_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("DOCS_BRANCH_REGEX", content)

        node_bin = shutil.which("node")
        if not node_bin:
            self.skipTest("node is not installed on PATH")

        js_functions = _extract_branch_flow_script(content)
        harness = (
            js_functions
            + "\n"
            + """
const cases = [
  ["docs/wiki", "main", true],
  ["docs/readme-fix", "main", true],
  ["release/1.7.1", "main", true],
  ["main", "release/1.7.1", true],
  ["release/1.7.0", "release/1.8.0", true],
  ["feature/x", "release/1.8.0", true],
  ["wiki", "main", false],
  ["feature/wiki", "main", false],
  ["fix/typo", "main", false],
  ["release/1.8.0", "release/1.7.0", false],
];
const results = cases.map(([head, base, expected]) => {
  const actual = validateBranchFlow(head, base);
  return { head, base, expected, allowed: actual.allowed, reason: actual.reason };
});
console.log(JSON.stringify(results));
"""
        )
        proc = subprocess.run(
            [node_bin, "-e", harness],
            capture_output=True,
            text=True,
            check=True,
        )
        results = json.loads(proc.stdout)
        for item in results:
            with self.subTest(head=item["head"], base=item["base"]):
                self.assertEqual(item["allowed"], item["expected"], item["reason"])

    def test_enforce_branch_flow_allows_hotfix_branches_to_main(self):
        content = BRANCH_FLOW_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("HOTFIX_BRANCH_REGEX", content)

        node_bin = shutil.which("node")
        if not node_bin:
            self.skipTest("node is not installed on PATH")

        js_functions = _extract_branch_flow_script(content)
        harness = (
            js_functions
            + "\n"
            + """
const cases = [
  ["hotfix/ota-db-and-dry-run", "main", true],
  ["hotfix/1.7.0-patch", "main", true],
  ["hotfix", "main", false],
];
const results = cases.map(([head, base, expected]) => {
  const actual = validateBranchFlow(head, base);
  return { head, base, expected, allowed: actual.allowed, reason: actual.reason };
});
console.log(JSON.stringify(results));
"""
        )
        proc = subprocess.run(
            [node_bin, "-e", harness],
            capture_output=True,
            text=True,
            check=True,
        )
        results = json.loads(proc.stdout)
        for item in results:
            with self.subTest(head=item["head"], base=item["base"]):
                self.assertEqual(item["allowed"], item["expected"], item["reason"])

    def test_ci_workflow_triggers_on_docs_branches(self):
        content = CI_WORKFLOW.read_text(encoding="utf-8")
        push_match = re.search(r"(?ms)^  push:\s*\n(.*?)(?=^  pull_request:|\Z)", content)
        self.assertIsNotNone(push_match, "Missing push trigger in ci.yml")
        self.assertIn("'docs/**'", push_match.group(1))

    def test_sync_wiki_workflow_contract(self):
        self.assertTrue(
            SYNC_WIKI_WORKFLOW.is_file(),
            f"Missing wiki sync workflow at {SYNC_WIKI_WORKFLOW}",
        )
        content = SYNC_WIKI_WORKFLOW.read_text(encoding="utf-8")
        self.assertRegex(content, r"(?ms)^on:\s*.*?push:\s*.*?branches:\s*\[\s*main\s*\]")
        self.assertIn("docs/wiki/**", content)
        self.assertIn("workflow_dispatch:", content)
        self.assertRegex(content, r"(?ms)^permissions:\s*\n\s*contents:\s*write")
        self.assertIn("concurrency:", content)
        self.assertIn(".wiki.git", content)
        self.assertIn("docs/wiki/*.md", content)
        self.assertIn("git diff --cached --quiet", content)


class TestWikiContentAndLinks(unittest.TestCase):
    def test_expected_pages_and_layout_files_exist(self):
        self.assertTrue(WIKI_DIR.is_dir(), f"Missing wiki directory {WIKI_DIR}")
        self.assertTrue((WIKI_DIR / "_Sidebar.md").is_file(), "Missing _Sidebar.md")
        self.assertTrue((WIKI_DIR / "_Footer.md").is_file(), "Missing _Footer.md")

        for page in EXPECTED_PAGES:
            with self.subTest(page=page):
                self.assertTrue((WIKI_DIR / f"{page}.md").is_file(), f"Missing {page}.md")
                self.assertTrue(
                    (WIKI_DIR / f"{page}-(DE).md").is_file(),
                    f"Missing {page}-(DE).md",
                )

    def test_strict_en_de_parity_and_language_switchers(self):
        self.assertTrue(WIKI_DIR.is_dir(), f"Missing wiki directory {WIKI_DIR}")
        content_files = [
            p.stem for p in sorted(WIKI_DIR.glob("*.md")) if not p.name.startswith("_")
        ]
        en_pages = {name for name in content_files if not name.endswith("-(DE)")}
        de_pages = {
            name[: -len("-(DE)")] for name in content_files if name.endswith("-(DE)")
        }

        self.assertEqual(en_pages, de_pages, "EN and DE wiki pages are out of parity")
        self.assertTrue(en_pages, "Expected at least one wiki page")

        for page in sorted(en_pages):
            en_text = (WIKI_DIR / f"{page}.md").read_text(encoding="utf-8")
            de_text = (WIKI_DIR / f"{page}-(DE).md").read_text(encoding="utf-8")
            with self.subTest(page=page):
                self.assertIn(f"({page}-(DE))", en_text, f"{page}.md lacks DE switcher link")
                self.assertIn(f"({page})", de_text, f"{page}-(DE).md lacks EN switcher link")

    def test_all_internal_wiki_links_and_screenshots_resolve(self):
        self.assertTrue(WIKI_DIR.is_dir(), f"Missing wiki directory {WIKI_DIR}")
        existing_pages = {p.stem for p in WIKI_DIR.glob("*.md")}

        for md_file in sorted(WIKI_DIR.glob("*.md")):
            raw_text = md_file.read_text(encoding="utf-8")
            text = _strip_code_segments(raw_text)

            # 1. [[Page]] and [[Label|Page]] wiki links
            for match in re.finditer(r"\[\[([^\]]+)\]\]", text):
                inner = match.group(1).strip()
                target = inner.split("|", 1)[-1].strip()
                target = target.split("#", 1)[0].removesuffix(".md")
                with self.subTest(file=md_file.name, wiki_link=inner):
                    self.assertIn(
                        target,
                        existing_pages,
                        f"Broken [[wiki-link]] '{inner}' in {md_file.name}",
                    )

            # 2. Markdown links [label](target) (excluding images ![alt](url)), supporting balanced parentheses like Page-(DE)
            for match in re.finditer(
                r"(?<!!)\[[^\]]+\]\(((?:[^()\s]+|\([^()\s]*\))+)(?:\s+\"[^\"]*\")?\)",
                text,
            ):
                target = match.group(1).strip()
                if target.startswith(("http://", "https://", "mailto:", "#")):
                    continue
                page_name = target.split("#", 1)[0].removesuffix(".md")
                with self.subTest(file=md_file.name, md_link=target):
                    self.assertIn(
                        page_name,
                        existing_pages,
                        f"Broken internal link '{target}' in {md_file.name}",
                    )

            # 3. Raw GitHub screenshot URLs must exist in docs/screenshots/
            for match in re.finditer(
                re.escape(RAW_SCREENSHOT_PREFIX) + r"([A-Za-z0-9_./-]+\.webp)",
                raw_text,
            ):
                rel_img = match.group(1)
                img_path = (SCREENSHOTS_DIR / rel_img).resolve()
                with self.subTest(file=md_file.name, screenshot=rel_img):
                    self.assertTrue(
                        img_path.is_file(),
                        f"Referenced screenshot '{rel_img}' in {md_file.name} does not exist",
                    )


class TestPreviewWikiServer(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if str(TOOL_DIR) not in sys.path:
            sys.path.insert(0, str(TOOL_DIR))

    def test_rewrite_wiki_markdown_links_and_screenshots(self):
        import preview_wiki

        sample = (
            "See [[Home]] and [[Startseite|Home-(DE)]].\n"
            "![Home](https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/home.webp)\n"
            "```markdown\n"
            "[[Keep-Literal]]\n"
            "https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/home.webp\n"
            "```\n"
        )
        rewritten = preview_wiki.rewrite_wiki_markdown(sample)
        self.assertIn("[Home](/Home)", rewritten)
        self.assertIn("[Startseite](/Home-(DE))", rewritten)
        self.assertIn("![Home](/screenshots/en/home.webp)", rewritten)
        self.assertIn("[[Keep-Literal]]", rewritten)
        self.assertIn(
            "```markdown\n[[Keep-Literal]]\nhttps://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/en/home.webp",
            rewritten,
        )

    def test_preview_server_routes_and_traversal_protection(self):
        import preview_wiki

        server = preview_wiki.create_server(
            host="127.0.0.1",
            port=0,
            wiki_dir=WIKI_DIR,
            screenshots_dir=SCREENSHOTS_DIR,
        )
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            def request_path(path: str) -> tuple[int, bytes]:
                conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
                try:
                    conn.request("GET", path)
                    resp = conn.getresponse()
                    return resp.status, resp.read()
                finally:
                    conn.close()

            status, body = request_path("/")
            self.assertEqual(status, 200)
            self.assertIn(b"PKScope", body)

            status, body = request_path("/Home")
            self.assertEqual(status, 200)
            self.assertIn(b"Home", body)

            status, body = request_path("/Home-(DE)")
            self.assertEqual(status, 200)
            self.assertIn(b"Deutsch", body)

            status, body = request_path("/screenshots/en/home.webp")
            self.assertEqual(status, 200)
            self.assertTrue(len(body) > 100)

            status, _ = request_path("/Does-Not-Exist")
            self.assertEqual(status, 404)

            for payload in [
                "/../README.md",
                "/screenshots/../../pubspec.yaml",
                "/%2e%2e/pubspec.yaml",
                "/screenshots/%2e%2e/%2e%2e/pubspec.yaml",
            ]:
                with self.subTest(traversal=payload):
                    status, body = request_path(payload)
                    self.assertIn(status, (403, 404))
                    self.assertNotIn(b"name: pkscope", body)
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=2)


if __name__ == "__main__":
    unittest.main()
