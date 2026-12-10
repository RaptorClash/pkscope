#!/usr/bin/env python3
"""Zero-dependency local preview server for PKScope's GitHub Wiki (docs/wiki/).

Usage:
    python tool/preview_wiki.py
    python tool/preview_wiki.py --port 8765 --no-open
"""

from __future__ import annotations

import argparse
import html
import json
import mimetypes
import re
import threading
import urllib.parse
import webbrowser
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_WIKI_DIR = REPO_ROOT / "docs" / "wiki"
DEFAULT_SCREENSHOTS_DIR = REPO_ROOT / "docs" / "screenshots"

RAW_SCREENSHOT_PREFIX = (
    "https://raw.githubusercontent.com/RaptorClash/pkscope/main/docs/screenshots/"
)

_FENCE_SPLIT_RE = re.compile(r"(?ms)(^```.*?^```[ \t]*$)")
_WIKI_LINK_RE = re.compile(r"\[\[([^\]]+)\]\]")


def _rewrite_non_code_segment(segment: str) -> str:
    """Rewrites GitHub Wiki links and raw screenshot URLs in a non-fenced text segment."""

    def _replace_wiki_link(match: re.Match[str]) -> str:
        inner = match.group(1).strip()
        if "|" in inner:
            label, target = inner.split("|", 1)
            label = label.strip()
            target = target.strip()
        else:
            label = inner
            target = inner
        target = target.removesuffix(".md").lstrip("/")
        return f"[{label}](/{target})"

    rewritten = _WIKI_LINK_RE.sub(_replace_wiki_link, segment)
    rewritten = rewritten.replace(RAW_SCREENSHOT_PREFIX, "/screenshots/")
    return rewritten


def rewrite_wiki_markdown(text: str) -> str:
    """Rewrites GitHub Wiki syntax and raw screenshot URLs for local preview.

    Fenced code blocks (``` ... ```) are left completely untouched.
    """
    parts = _FENCE_SPLIT_RE.split(text)
    out: list[str] = []
    for idx, part in enumerate(parts):
        if idx % 2 == 1:
            out.append(part)
        else:
            out.append(_rewrite_non_code_segment(part))
    return "".join(out)


def resolve_safe_path(base_dir: Path, rel_path: str) -> Path | None:
    """Resolves a relative URL path strictly inside base_dir, rejecting traversal."""
    decoded = urllib.parse.unquote(rel_path).replace("\\", "/").lstrip("/")
    if not decoded or "\x00" in decoded:
        return None
    parts = [p for p in decoded.split("/") if p]
    if any(p in (".", "..") for p in parts):
        return None

    base_resolved = base_dir.resolve()
    candidate = (base_resolved / Path(*parts)).resolve()
    try:
        candidate.relative_to(base_resolved)
    except ValueError:
        return None
    return candidate


def _read_optional_markdown(path: Path) -> str:
    if path.is_file():
        return rewrite_wiki_markdown(path.read_text(encoding="utf-8"))
    return ""


def _render_page_html(
    page_name: str,
    markdown_source: str,
    sidebar_source: str,
    footer_source: str,
    all_pages: list[str],
) -> str:
    is_de = page_name.endswith("-(DE)")
    counterpart = page_name[: -len("-(DE)")] if is_de else f"{page_name}-(DE)"
    has_counterpart = counterpart in all_pages

    page_links_html = "\n".join(
        f'<li><a href="/{html.escape(p)}" class="page-link{" active" if p == page_name else ""}">{html.escape(p.replace("-", " "))}</a></li>'
        for p in all_pages
    )

    counterpart_btn = (
        f'<a class="btn" href="/{html.escape(counterpart)}">'
        f'{"🇬🇧 English" if is_de else "🇩🇪 Deutsch"}</a>'
        if has_counterpart
        else ""
    )

    payload = {
        "article": markdown_source,
        "sidebar": sidebar_source,
        "footer": footer_source,
    }
    payload_json = json.dumps(payload).replace("</", "<\\/")

    title = html.escape(page_name.replace("-", " "))
    return f"""<!DOCTYPE html>
<html lang="{"de" if is_de else "en"}" data-theme="dark">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>{title} · PKScope Wiki Preview</title>
  <style>
    :root {{
      --bg: #0d1117;
      --surface: #161b22;
      --border: #30363d;
      --text: #e6edf3;
      --muted: #8b949e;
      --accent: #58a6ff;
      --code-bg: #1f242c;
      --blockquote-border: #3b434b;
    }}
    html[data-theme="light"] {{
      --bg: #ffffff;
      --surface: #f6f8fa;
      --border: #d0d7de;
      --text: #1f2328;
      --muted: #656d76;
      --accent: #0969da;
      --code-bg: #eff1f3;
      --blockquote-border: #d0d7de;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.6;
    }}
    header {{
      background: var(--surface);
      border-bottom: 1px solid var(--border);
      padding: 12px 24px;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      flex-wrap: wrap;
    }}
    .brand {{
      display: flex;
      align-items: center;
      gap: 10px;
      font-weight: 600;
      font-size: 16px;
    }}
    .badge {{
      font-size: 12px;
      padding: 2px 8px;
      border-radius: 999px;
      border: 1px solid var(--border);
      color: var(--muted);
    }}
    .actions {{ display: flex; gap: 8px; align-items: center; }}
    .btn {{
      background: var(--bg);
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 5px 12px;
      font-size: 13px;
      cursor: pointer;
      text-decoration: none;
    }}
    .btn:hover {{ border-color: var(--accent); color: var(--accent); }}
    .container {{
      max-width: 1240px;
      margin: 24px auto;
      padding: 0 20px;
      display: grid;
      grid-template-columns: minmax(0, 1fr) 290px;
      gap: 24px;
      align-items: start;
    }}
    @media (max-width: 920px) {{
      .container {{ grid-template-columns: 1fr; }}
    }}
    .card {{
      background: var(--bg);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 24px 28px;
      overflow-x: auto;
    }}
    .sidebar-card {{
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 16px 18px;
      font-size: 14px;
    }}
    .sidebar-card + .sidebar-card {{ margin-top: 16px; }}
    .footer-card {{
      max-width: 1240px;
      margin: 0 auto 36px;
      padding: 0 20px;
    }}
    .footer-inner {{
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 14px 20px;
      font-size: 13px;
      color: var(--muted);
    }}
    a {{ color: var(--accent); text-decoration: none; }}
    a:hover {{ text-decoration: underline; }}
    h1, h2, h3 {{ border-bottom: 1px solid var(--border); padding-bottom: 0.3em; margin-top: 1.4em; }}
    h1:first-child {{ margin-top: 0; }}
    blockquote {{
      margin: 12px 0;
      padding: 6px 14px;
      border-left: 4px solid var(--blockquote-border);
      background: var(--surface);
      border-radius: 0 6px 6px 0;
    }}
    code {{
      background: var(--code-bg);
      padding: 2px 6px;
      border-radius: 4px;
      font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
      font-size: 0.9em;
    }}
    pre {{
      background: var(--code-bg);
      padding: 14px;
      border-radius: 6px;
      overflow-x: auto;
      border: 1px solid var(--border);
    }}
    pre code {{ background: none; padding: 0; }}
    table {{ border-collapse: collapse; width: 100%; margin: 14px 0; }}
    th, td {{ border: 1px solid var(--border); padding: 8px 12px; text-align: left; }}
    th {{ background: var(--surface); }}
    img {{ max-width: 100%; height: auto; border-radius: 6px; border: 1px solid var(--border); }}
    ul.page-list {{ list-style: none; padding-left: 0; margin: 8px 0 0; }}
    ul.page-list li {{ margin: 4px 0; }}
    .page-link.active {{ font-weight: 700; text-decoration: underline; }}
  </style>
</head>
<body>
  <header>
    <div class="brand">
      <a href="/Home">🟣 PKScope Wiki</a>
      <span class="badge">Local Live Preview</span>
    </div>
    <div class="actions">
      <a class="btn" href="/Home">Home</a>
      {counterpart_btn}
      <button class="btn" id="theme-toggle" type="button">☀️ Light / 🌙 Dark</button>
    </div>
  </header>

  <main class="container">
    <article class="card" id="wiki-article">Loading...</article>
    <aside>
      <div class="sidebar-card" id="wiki-sidebar"></div>
      <div class="sidebar-card">
        <strong>All Pages ({len(all_pages)})</strong>
        <ul class="page-list">{page_links_html}</ul>
      </div>
    </aside>
  </main>

  <footer class="footer-card">
    <div class="footer-inner" id="wiki-footer"></div>
  </footer>

  <script src="https://cdn.jsdelivr.net/npm/marked/marked.min.js"></script>
  <script>
    const PAYLOAD = {payload_json};
    const root = document.documentElement;
    const savedTheme = localStorage.getItem("pkscope-wiki-theme");
    if (savedTheme === "light" || savedTheme === "dark") {{
      root.setAttribute("data-theme", savedTheme);
    }}
    document.getElementById("theme-toggle").addEventListener("click", () => {{
      const next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
      root.setAttribute("data-theme", next);
      localStorage.setItem("pkscope-wiki-theme", next);
    }});

    function renderMarkdown(targetId, md) {{
      const el = document.getElementById(targetId);
      if (!el) return;
      if (window.marked && typeof window.marked.parse === "function") {{
        el.innerHTML = window.marked.parse(md || "", {{ gfm: true, breaks: false }});
      }} else {{
        const pre = document.createElement("pre");
        pre.textContent = md || "";
        el.replaceChildren(pre);
      }}
    }}

    renderMarkdown("wiki-article", PAYLOAD.article);
    renderMarkdown("wiki-sidebar", PAYLOAD.sidebar);
    renderMarkdown("wiki-footer", PAYLOAD.footer);
  </script>
</body>
</html>
"""


def create_server(
    host: str = "127.0.0.1",
    port: int = 8765,
    wiki_dir: Path | None = None,
    screenshots_dir: Path | None = None,
) -> ThreadingHTTPServer:
    """Creates a ThreadingHTTPServer serving local GitHub Wiki previews."""
    resolved_wiki = (wiki_dir or DEFAULT_WIKI_DIR).resolve()
    resolved_screenshots = (screenshots_dir or DEFAULT_SCREENSHOTS_DIR).resolve()

    class WikiPreviewHandler(BaseHTTPRequestHandler):
        def log_message(self, format: str, *args: object) -> None:
            return

        def _send_bytes(
            self, status: HTTPStatus, content_type: str, data: bytes
        ) -> None:
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self) -> None:
            parsed = urllib.parse.urlsplit(self.path)
            raw_path = parsed.path
            decoded_path = urllib.parse.unquote(raw_path).replace("\\", "/")

            if "/../" in decoded_path or decoded_path.startswith("/..") or decoded_path == "..":
                self._send_bytes(
                    HTTPStatus.FORBIDDEN,
                    "text/plain; charset=utf-8",
                    b"Forbidden",
                )
                return

            if raw_path.startswith("/screenshots/"):
                rel_img = raw_path[len("/screenshots/") :]
                img_path = resolve_safe_path(resolved_screenshots, rel_img)
                if img_path is None:
                    self._send_bytes(
                        HTTPStatus.FORBIDDEN,
                        "text/plain; charset=utf-8",
                        b"Forbidden",
                    )
                    return
                if not img_path.is_file():
                    self._send_bytes(
                        HTTPStatus.NOT_FOUND,
                        "text/plain; charset=utf-8",
                        b"Screenshot not found",
                    )
                    return
                mime_type, _ = mimetypes.guess_type(img_path.name)
                self._send_bytes(
                    HTTPStatus.OK,
                    mime_type or "application/octet-stream",
                    img_path.read_bytes(),
                )
                return

            slug = decoded_path.lstrip("/")
            if not slug:
                slug = "Home"
            slug = slug.removesuffix(".md")

            page_path = resolve_safe_path(resolved_wiki, f"{slug}.md")
            if page_path is None:
                self._send_bytes(
                    HTTPStatus.FORBIDDEN,
                    "text/plain; charset=utf-8",
                    b"Forbidden",
                )
                return
            if not page_path.is_file():
                self._send_bytes(
                    HTTPStatus.NOT_FOUND,
                    "text/html; charset=utf-8",
                    f"<h1>404 - Wiki Page Not Found</h1><p>{html.escape(slug)}</p><p><a href='/Home'>Back to Home</a></p>".encode(
                        "utf-8"
                    ),
                )
                return

            all_pages = sorted(
                p.stem for p in resolved_wiki.glob("*.md") if not p.name.startswith("_")
            )
            article_md = rewrite_wiki_markdown(page_path.read_text(encoding="utf-8"))
            sidebar_md = _read_optional_markdown(resolved_wiki / "_Sidebar.md")
            footer_md = _read_optional_markdown(resolved_wiki / "_Footer.md")

            html_doc = _render_page_html(
                page_name=slug,
                markdown_source=article_md,
                sidebar_source=sidebar_md,
                footer_source=footer_md,
                all_pages=all_pages,
            )
            self._send_bytes(
                HTTPStatus.OK,
                "text/html; charset=utf-8",
                html_doc.encode("utf-8"),
            )

    return ThreadingHTTPServer((host, port), WikiPreviewHandler)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Preview PKScope docs/wiki/ locally in a GitHub-Wiki-style viewer."
    )
    parser.add_argument("--host", default="127.0.0.1", help="Bind host (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8765, help="Bind port (default: 8765)")
    parser.add_argument(
        "--no-open",
        action="store_true",
        help="Do not open a browser tab automatically",
    )
    args = parser.parse_args(argv)

    if not DEFAULT_WIKI_DIR.is_dir():
        print(f"Error: Wiki directory not found: {DEFAULT_WIKI_DIR}")
        return 1

    server = create_server(host=args.host, port=args.port)
    actual_port = server.server_address[1]
    url = f"http://{args.host}:{actual_port}/Home"
    print(f"PKScope Wiki Preview running at {url} (Press Ctrl+C to stop)")

    if not args.no_open:
        threading.Timer(0.3, lambda: webbrowser.open(url)).start()

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping preview server.")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
