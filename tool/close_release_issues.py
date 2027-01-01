#!/usr/bin/env python3
"""
Automatically closes issues marked with `fixed-in-next-release` in the
matching release milestone (`vx.y.z`) and closes the milestone once no open
issues remain.
"""

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

DEFAULT_LABEL = "fixed-in-next-release"
GITHUB_API_BASE = "https://api.github.com"


class GitHubApiError(RuntimeError):
    """Error raised when the GitHub REST API returns a non-2xx status."""

    def __init__(self, status: int, message: str):
        super().__init__(f"GitHub API error ({status}): {message}")
        self.status = status
        self.message = message


class GitHubApiClient:
    """Minimal stdlib-only GitHub REST API v3 client with pagination support."""

    def __init__(self, token: str, api_base: str = GITHUB_API_BASE):
        if not token:
            raise ValueError("GitHub token must not be empty.")
        self.token = token
        self.api_base = api_base.rstrip("/")

    def request(
        self,
        method: str,
        path_or_url: str,
        params: Optional[Dict[str, str]] = None,
        body: Optional[Dict[str, Any]] = None,
    ) -> Tuple[Any, Dict[str, str]]:
        if path_or_url.startswith("http://") or path_or_url.startswith("https://"):
            url = path_or_url
        else:
            url = f"{self.api_base}{path_or_url}"

        if params:
            separator = "&" if "?" in url else "?"
            url = f"{url}{separator}{urllib.parse.urlencode(params)}"

        data_bytes = None
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "pkscope-release-automation",
        }
        if body is not None:
            data_bytes = json.dumps(body).encode("utf-8")
            headers["Content-Type"] = "application/json"

        req = urllib.request.Request(url, data=data_bytes, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read().decode("utf-8")
                resp_headers = {k: v for k, v in resp.headers.items()}
                if not raw:
                    return None, resp_headers
                return json.loads(raw), resp_headers
        except urllib.error.HTTPError as exc:
            err_body = ""
            try:
                err_body = exc.read().decode("utf-8", errors="replace")
            except Exception:
                err_body = str(exc.reason)
            raise GitHubApiError(exc.code, err_body) from exc

    def get_paginated(
        self,
        path: str,
        params: Optional[Dict[str, str]] = None,
    ) -> List[Dict[str, Any]]:
        results: List[Dict[str, Any]] = []
        next_url: Optional[str] = path
        first_call = True

        while next_url:
            data, headers = self.request(
                "GET",
                next_url,
                params=params if first_call else None,
            )
            first_call = False
            if isinstance(data, list):
                results.extend(data)
            elif data is not None:
                results.append(data)

            next_url = _extract_next_link(headers)

        return results


def _extract_next_link(headers: Dict[str, str]) -> Optional[str]:
    link_header = ""
    for key, value in headers.items():
        if key.lower() == "link":
            link_header = value
            break
    if not link_header:
        return None
    for part in link_header.split(","):
        if 'rel="next"' in part:
            match = re.search(r"<([^>]+)>", part)
            if match:
                return match.group(1)
    return None


def normalize_release_tag(tag: str) -> str:
    """Normalizes a version tag like '1.7.1' or 'V1.7.1' to 'v1.7.1'."""
    cleaned = (tag or "").strip()
    if not cleaned:
        raise ValueError("Release tag must not be empty.")
    if cleaned[0] in ("v", "V"):
        return f"v{cleaned[1:]}"
    return f"v{cleaned}"


def build_release_comment(repo: str, tag: str) -> str:
    """Builds an idempotent markdown release comment with a release tag link."""
    release_url = f"https://github.com/{repo}/releases/tag/{tag}"
    return "\n".join(
        [
            f"<!-- release-closed-{tag} -->",
            f"### Released in [`{tag}`]({release_url})",
            "",
            f"This issue has been resolved and is now included in the [`{tag}`]({release_url}) release.",
        ]
    )


def _has_label(issue: Dict[str, Any], label_name: str) -> bool:
    target = label_name.lower()
    return any((lbl.get("name") or "").lower() == target for lbl in issue.get("labels", []))


def close_release_issues(
    client: Any,
    repo: str,
    tag: str,
    label: str = DEFAULT_LABEL,
    dry_run: bool = False,
) -> Dict[str, Any]:
    """
    Closes open issues in the milestone matching `tag` that also carry `label`,
    then closes the milestone if zero open issues remain.
    """
    normalized_tag = normalize_release_tag(tag)
    summary: Dict[str, Any] = {
        "tag": normalized_tag,
        "label": label,
        "dry_run": dry_run,
        "milestone_found": False,
        "milestone_number": None,
        "closed_issues": [],
        "skipped_issues": [],
        "errors": [],
        "remaining_open_issues": 0,
        "milestone_closed": False,
        "would_close_milestone": False,
    }

    milestones = client.get_paginated(
        f"/repos/{repo}/milestones",
        {"state": "open", "per_page": "100"},
    )
    milestone = next(
        (m for m in milestones if (m.get("title") or "").strip().lower() == normalized_tag.lower()),
        None,
    )
    if milestone is None:
        print(f"No open milestone matching '{normalized_tag}' found. Nothing to close.")
        return summary

    milestone_number = milestone["number"]
    summary["milestone_found"] = True
    summary["milestone_number"] = milestone_number

    candidates = client.get_paginated(
        f"/repos/{repo}/issues",
        {
            "state": "open",
            "milestone": str(milestone_number),
            "labels": label,
            "per_page": "100",
        },
    )

    marker = f"<!-- release-closed-{normalized_tag} -->"
    comment_body = build_release_comment(repo, normalized_tag)
    encoded_label = urllib.parse.quote(label, safe="")

    for item in candidates:
        issue_number = item.get("number")
        if "pull_request" in item or item.get("state") != "open" or not _has_label(item, label):
            if issue_number is not None:
                summary["skipped_issues"].append(issue_number)
            continue

        if dry_run:
            summary["closed_issues"].append(issue_number)
            continue

        try:
            comments = client.get_paginated(
                f"/repos/{repo}/issues/{issue_number}/comments",
                {"per_page": "100"},
            )
            already_commented = any(marker in (c.get("body") or "") for c in comments)
            if not already_commented:
                client.request(
                    "POST",
                    f"/repos/{repo}/issues/{issue_number}/comments",
                    body={"body": comment_body},
                )

            try:
                client.request(
                    "DELETE",
                    f"/repos/{repo}/issues/{issue_number}/labels/{encoded_label}",
                )
            except GitHubApiError as exc:
                if exc.status != 404:
                    raise

            client.request(
                "PATCH",
                f"/repos/{repo}/issues/{issue_number}",
                body={"state": "closed", "state_reason": "completed"},
            )
            summary["closed_issues"].append(issue_number)
        except Exception as exc:
            msg = f"Failed to close issue #{issue_number}: {exc}"
            print(f"::warning::{msg}", file=sys.stderr)
            summary["errors"].append(msg)

    open_in_milestone = client.get_paginated(
        f"/repos/{repo}/issues",
        {
            "state": "open",
            "milestone": str(milestone_number),
            "per_page": "100",
        },
    )
    remaining = [
        item["number"]
        for item in open_in_milestone
        if "pull_request" not in item
        and not (dry_run and item["number"] in summary["closed_issues"])
    ]
    summary["remaining_open_issues"] = len(remaining)

    if len(remaining) == 0 and len(summary["errors"]) == 0:
        if dry_run:
            summary["would_close_milestone"] = True
        else:
            client.request(
                "PATCH",
                f"/repos/{repo}/milestones/{milestone_number}",
                body={"state": "closed"},
            )
            summary["milestone_closed"] = True

    return summary


def _write_step_summary(summary: Dict[str, Any]) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY", "").strip()
    if not summary_path:
        return
    mode = "DRY-RUN" if summary["dry_run"] else "LIVE"
    lines = [
        f"## Release Issue & Milestone Cleanup ({mode})",
        "",
        f"- **Tag / Milestone:** `{summary['tag']}` (found: `{summary['milestone_found']}`)",
        f"- **Required Label:** `{summary['label']}`",
        f"- **Closed Issues ({len(summary['closed_issues'])}):** "
        + (", ".join(f"#{n}" for n in summary["closed_issues"]) or "None"),
        f"- **Remaining Open Issues in Milestone:** {summary['remaining_open_issues']}",
        f"- **Milestone Closed:** `{summary['milestone_closed']}`",
    ]
    if summary["errors"]:
        lines.append("")
        lines.append("### Warnings / Errors")
        for err in summary["errors"]:
            lines.append(f"- {err}")
    with open(summary_path, "a", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Close fixed-in-next-release issues and completed release milestone.",
    )
    parser.add_argument("--repo", required=True, help="Repository in 'owner/name' format")
    parser.add_argument("--tag", required=True, help="Published release tag (e.g. v1.7.1)")
    parser.add_argument("--label", default=DEFAULT_LABEL, help="Label required to close an issue")
    parser.add_argument("--dry-run", action="store_true", help="Inspect without mutating GitHub state")
    args = parser.parse_args(argv)

    token = os.environ.get("GITHUB_TOKEN", "").strip()
    if not token:
        print("::error::GITHUB_TOKEN environment variable is required.", file=sys.stderr)
        return 1

    client = GitHubApiClient(token=token)
    summary = close_release_issues(
        client=client,
        repo=args.repo,
        tag=args.tag,
        label=args.label,
        dry_run=args.dry_run,
    )
    print(json.dumps(summary, indent=2))
    _write_step_summary(summary)
    return 1 if summary["errors"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
