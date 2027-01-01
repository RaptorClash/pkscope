import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock
from urllib.parse import parse_qs, urlparse

sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent / "tool"))

from close_release_issues import (  # noqa: E402
    DEFAULT_LABEL,
    GitHubApiError,
    _write_step_summary,
    build_release_comment,
    close_release_issues,
    normalize_release_tag,
)


class FakeGitHubApiClient:
    """In-memory mock implementing GitHubApiClient's request/get_paginated interface."""

    def __init__(
        self,
        *,
        milestones=None,
        issues=None,
        comments=None,
        paginated_pages=None,
        fail_on_close_issues=None,
        missing_label_404_issues=None,
    ):
        self.milestones = list(milestones or [])
        self.issues = list(issues or [])
        self.comments = {k: list(v) for k, v in (comments or {}).items()}
        self.paginated_pages = dict(paginated_pages or {})
        self.fail_on_close_issues = set(fail_on_close_issues or [])
        self.missing_label_404_issues = set(missing_label_404_issues or [])
        self.calls = []

    def request(self, method, path, params=None, body=None):
        self.calls.append((method, path, params, body))

        # POST /repos/{owner}/{repo}/issues/{num}/comments
        if method == "POST" and path.endswith("/comments"):
            issue_num = int(path.split("/")[-2])
            self.comments.setdefault(issue_num, []).append(body)
            return body, {}

        # DELETE /repos/{owner}/{repo}/issues/{num}/labels/{label}
        if method == "DELETE" and "/labels/" in path:
            parts = path.split("/")
            issue_num = int(parts[-3])
            label_name = parts[-1]
            if issue_num in self.missing_label_404_issues:
                raise GitHubApiError(status=404, message="Label does not exist")
            for issue in self.issues:
                if issue["number"] == issue_num:
                    issue["labels"] = [
                        lbl
                        for lbl in issue.get("labels", [])
                        if lbl.get("name", "").lower() != label_name.lower()
                    ]
            return None, {}

        # PATCH /repos/{owner}/{repo}/issues/{num}
        if method == "PATCH" and "/issues/" in path:
            issue_num = int(path.split("/")[-1])
            if issue_num in self.fail_on_close_issues:
                raise GitHubApiError(status=500, message="Simulated server error")
            for issue in self.issues:
                if issue["number"] == issue_num:
                    issue.update(body or {})
                    return issue, {}
            raise GitHubApiError(status=404, message="Issue not found")

        # PATCH /repos/{owner}/{repo}/milestones/{num}
        if method == "PATCH" and "/milestones/" in path:
            ms_num = int(path.split("/")[-1])
            for ms in self.milestones:
                if ms["number"] == ms_num:
                    ms.update(body or {})
                    return ms, {}
            raise GitHubApiError(status=404, message="Milestone not found")

        # GET single-page fallback (supports full URL with ?page=... for pagination tests)
        if method == "GET":
            parsed = urlparse(path)
            clean_path = parsed.path
            query = parse_qs(parsed.query)
            if clean_path in self.paginated_pages:
                page = int(query.get("page", [params.get("page", "1") if params else "1"])[0])
                pages = self.paginated_pages[clean_path]
                data = pages[page - 1] if 1 <= page <= len(pages) else []
                headers = {}
                if page < len(pages):
                    headers["Link"] = f'<https://api.github.com{clean_path}?page={page + 1}>; rel="next"'
                return data, headers

        raise AssertionError(f"Unexpected request: {method} {path} params={params}")

    def get_paginated(self, path, params=None):
        self.calls.append(("GET_PAGINATED", path, params, None))

        if path in self.paginated_pages:
            items = []
            page = 1
            next_url = path
            while next_url:
                page_params = dict(params or {})
                if "?" not in next_url:
                    page_params["page"] = str(page)
                data, headers = self.request("GET", next_url, params=page_params if "?" not in next_url else None)
                items.extend(data)
                link_header = headers.get("Link", "")
                next_url = None
                if 'rel="next"' in link_header:
                    next_url = link_header.split("<", 1)[1].split(">", 1)[0]
                page += 1
            return items

        if path.endswith("/milestones"):
            state = (params or {}).get("state", "open")
            return [m for m in self.milestones if state == "all" or m.get("state") == state]

        if path.endswith("/issues"):
            state = (params or {}).get("state", "open")
            milestone_num = (params or {}).get("milestone")
            label_filter = (params or {}).get("labels")
            result = []
            for issue in self.issues:
                if state != "all" and issue.get("state") != state:
                    continue
                if milestone_num is not None:
                    ms = issue.get("milestone")
                    if not ms or str(ms.get("number")) != str(milestone_num):
                        continue
                if label_filter:
                    names = {lbl.get("name", "").lower() for lbl in issue.get("labels", [])}
                    if label_filter.lower() not in names:
                        continue
                result.append(issue)
            return result

        if path.endswith("/comments"):
            issue_num = int(path.split("/")[-2])
            return list(self.comments.get(issue_num, []))

        raise AssertionError(f"Unexpected get_paginated: {path} params={params}")


def _issue(number, *, milestone_number=1, labels=None, state="open", is_pr=False):
    item = {
        "number": number,
        "state": state,
        "milestone": {"number": milestone_number} if milestone_number is not None else None,
        "labels": [{"name": name} for name in (labels or [])],
    }
    if is_pr:
        item["pull_request"] = {"url": f"https://api.github.com/repos/RaptorClash/pkscope/pulls/{number}"}
    return item


class TestCloseReleaseIssues(unittest.TestCase):
    def test_normalize_release_tag_prepends_v_and_rejects_empty(self):
        self.assertEqual(normalize_release_tag("1.7.1"), "v1.7.1")
        self.assertEqual(normalize_release_tag("v1.7.1"), "v1.7.1")
        self.assertEqual(normalize_release_tag(" V1.7.1 "), "v1.7.1")
        with self.assertRaises(ValueError):
            normalize_release_tag("   ")

    def test_happy_path_closes_matching_issues_and_empty_milestone(self):
        client = FakeGitHubApiClient(
            milestones=[{"number": 7, "title": "v1.7.1", "state": "open"}],
            issues=[
                _issue(55, milestone_number=7, labels=[DEFAULT_LABEL, "enhancement"]),
                _issue(60, milestone_number=7, labels=[DEFAULT_LABEL]),
            ],
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "v1.7.1")

        self.assertTrue(summary["milestone_found"])
        self.assertEqual(summary["closed_issues"], [55, 60])
        self.assertEqual(summary["errors"], [])
        self.assertEqual(summary["remaining_open_issues"], 0)
        self.assertTrue(summary["milestone_closed"])

        for num in (55, 60):
            issue = next(i for i in client.issues if i["number"] == num)
            self.assertEqual(issue["state"], "closed")
            self.assertEqual(issue["state_reason"], "completed")
            self.assertNotIn(DEFAULT_LABEL, [l["name"] for l in issue["labels"]])
            comments = client.comments[num]
            self.assertEqual(len(comments), 1)
            self.assertIn("<!-- release-closed-v1.7.1 -->", comments[0]["body"])
            self.assertIn("https://github.com/RaptorClash/pkscope/releases/tag/v1.7.1", comments[0]["body"])

        self.assertEqual(client.milestones[0]["state"], "closed")

    def test_guardrail_unlabeled_open_issues_stay_open_and_keep_milestone_open(self):
        client = FakeGitHubApiClient(
            milestones=[{"number": 7, "title": "v1.7.1", "state": "open"}],
            issues=[
                _issue(55, milestone_number=7, labels=[DEFAULT_LABEL]),
                _issue(88, milestone_number=7, labels=["bug"]),
            ],
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "v1.7.1")

        self.assertEqual(summary["closed_issues"], [55])
        self.assertEqual(summary["remaining_open_issues"], 1)
        self.assertFalse(summary["milestone_closed"])

        issue_88 = next(i for i in client.issues if i["number"] == 88)
        self.assertEqual(issue_88["state"], "open")
        self.assertNotIn(88, client.comments)
        self.assertEqual(client.milestones[0]["state"], "open")

    def test_guardrail_pull_requests_are_ignored_everywhere(self):
        client = FakeGitHubApiClient(
            milestones=[{"number": 7, "title": "v1.7.1", "state": "open"}],
            issues=[
                _issue(55, milestone_number=7, labels=[DEFAULT_LABEL]),
                _issue(99, milestone_number=7, labels=[DEFAULT_LABEL], is_pr=True),
                _issue(100, milestone_number=7, labels=[], is_pr=True),
            ],
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "v1.7.1")

        self.assertEqual(summary["closed_issues"], [55])
        self.assertEqual(summary["remaining_open_issues"], 0)
        self.assertTrue(summary["milestone_closed"])
        self.assertEqual(next(i for i in client.issues if i["number"] == 99)["state"], "open")

    def test_guardrail_missing_or_closed_milestone_exits_cleanly(self):
        client = FakeGitHubApiClient(
            milestones=[{"number": 6, "title": "v1.7.0", "state": "closed"}],
            issues=[_issue(55, milestone_number=6, labels=[DEFAULT_LABEL])],
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "v1.7.1")

        self.assertFalse(summary["milestone_found"])
        self.assertEqual(summary["closed_issues"], [])
        self.assertFalse(summary["milestone_closed"])
        write_calls = [c for c in client.calls if c[0] in ("POST", "PATCH", "DELETE")]
        self.assertEqual(write_calls, [])

    def test_idempotency_skips_duplicate_comment_and_ignores_404_label_removal(self):
        marker_comment = {"body": build_release_comment("RaptorClash/pkscope", "v1.7.1")}
        client = FakeGitHubApiClient(
            milestones=[{"number": 7, "title": "v1.7.1", "state": "open"}],
            issues=[_issue(55, milestone_number=7, labels=[DEFAULT_LABEL])],
            comments={55: [marker_comment]},
            missing_label_404_issues={55},
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "v1.7.1")

        self.assertEqual(summary["closed_issues"], [55])
        self.assertEqual(summary["errors"], [])
        self.assertEqual(len(client.comments[55]), 1)
        self.assertEqual(client.issues[0]["state"], "closed")
        self.assertTrue(summary["milestone_closed"])

    def test_pagination_across_multiple_pages(self):
        client = FakeGitHubApiClient(
            milestones=[{"number": 7, "title": "v1.7.1", "state": "open"}],
            paginated_pages={
                "/repos/RaptorClash/pkscope/milestones": [
                    [{"number": 5, "title": "v1.6.0", "state": "open"}],
                    [{"number": 7, "title": "v1.7.1", "state": "open"}],
                ]
            },
            issues=[_issue(55, milestone_number=7, labels=[DEFAULT_LABEL])],
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "v1.7.1")

        self.assertTrue(summary["milestone_found"])
        self.assertEqual(summary["closed_issues"], [55])
        self.assertTrue(summary["milestone_closed"])

    def test_resilience_error_on_one_issue_continues_and_keeps_milestone_open(self):
        client = FakeGitHubApiClient(
            milestones=[{"number": 7, "title": "v1.7.1", "state": "open"}],
            issues=[
                _issue(55, milestone_number=7, labels=[DEFAULT_LABEL]),
                _issue(56, milestone_number=7, labels=[DEFAULT_LABEL]),
            ],
            fail_on_close_issues={55},
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "v1.7.1")

        self.assertEqual(summary["closed_issues"], [56])
        self.assertEqual(len(summary["errors"]), 1)
        self.assertFalse(summary["milestone_closed"])
        self.assertEqual(client.milestones[0]["state"], "open")

    def test_dry_run_makes_no_mutations_and_reports_planned_closes(self):
        client = FakeGitHubApiClient(
            milestones=[{"number": 7, "title": "V1.7.1", "state": "open"}],
            issues=[_issue(55, milestone_number=7, labels=[DEFAULT_LABEL])],
        )

        summary = close_release_issues(client, "RaptorClash/pkscope", "1.7.1", dry_run=True)

        self.assertTrue(summary["milestone_found"])
        self.assertEqual(summary["closed_issues"], [55])
        self.assertEqual(summary["remaining_open_issues"], 0)
        self.assertFalse(summary["milestone_closed"])
        self.assertTrue(summary["would_close_milestone"])
        write_calls = [c for c in client.calls if c[0] in ("POST", "PATCH", "DELETE")]
        self.assertEqual(write_calls, [])
        self.assertEqual(client.issues[0]["state"], "open")
        self.assertEqual(client.milestones[0]["state"], "open")

    def test_write_step_summary_appends_to_existing_content(self):
        summary = {
            "tag": "v1.7.1",
            "label": DEFAULT_LABEL,
            "dry_run": False,
            "milestone_found": True,
            "closed_issues": [142],
            "remaining_open_issues": 0,
            "milestone_closed": True,
            "errors": [],
        }
        with tempfile.TemporaryDirectory() as tmp:
            summary_file = Path(tmp) / "summary.md"
            initial = "## Existing Summary\n\nPrevious step output.\n"
            summary_file.write_text(initial, encoding="utf-8")

            with mock.patch.dict(os.environ, {"GITHUB_STEP_SUMMARY": str(summary_file)}):
                _write_step_summary(summary)
                _write_step_summary({**summary, "tag": "v1.7.2", "closed_issues": [143]})

            content = summary_file.read_text(encoding="utf-8")
            self.assertTrue(content.startswith(initial))
            self.assertIn("`v1.7.1`", content)
            self.assertIn("#142", content)
            self.assertIn("`v1.7.2`", content)
            self.assertIn("#143", content)

    def test_write_step_summary_creates_missing_file_and_ignores_blank_env(self):
        summary = {
            "tag": "v1.7.1",
            "label": DEFAULT_LABEL,
            "dry_run": True,
            "milestone_found": False,
            "closed_issues": [],
            "remaining_open_issues": 0,
            "milestone_closed": False,
            "errors": [],
        }
        with tempfile.TemporaryDirectory() as tmp:
            summary_file = Path(tmp) / "new_summary.md"
            with mock.patch.dict(os.environ, {"GITHUB_STEP_SUMMARY": str(summary_file)}):
                _write_step_summary(summary)
            self.assertTrue(summary_file.exists())
            self.assertIn("## Release Issue & Milestone Cleanup (DRY-RUN)", summary_file.read_text(encoding="utf-8"))

            with mock.patch.dict(os.environ, {"GITHUB_STEP_SUMMARY": "   "}):
                _write_step_summary(summary)

            with mock.patch.dict(os.environ, {}, clear=False):
                os.environ.pop("GITHUB_STEP_SUMMARY", None)
                _write_step_summary(summary)


if __name__ == "__main__":
    unittest.main()
