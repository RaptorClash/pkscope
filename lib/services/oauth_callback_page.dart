import 'dart:convert';

/// Renders a self-contained, light/dark-adaptive HTML5 callback page for the
/// localhost OAuth2 loopback server.
///
/// Produces zero external network requests and escapes all dynamic strings with
/// [HtmlEscape] to prevent XSS.
class OAuthCallbackPage {
  OAuthCallbackPage._();

  static const HtmlEscape _escape = HtmlEscape(HtmlEscapeMode.attribute);

  static const String _checkSvg =
      '<svg width="36" height="36" viewBox="0 0 24 24" fill="none" '
      'stroke="currentColor" stroke-width="2.5" stroke-linecap="round" '
      'stroke-linejoin="round"><path d="M20 6 9 17l-5-5"/></svg>';

  static const String _errorSvg =
      '<svg width="36" height="36" viewBox="0 0 24 24" fill="none" '
      'stroke="currentColor" stroke-width="2.5" stroke-linecap="round" '
      'stroke-linejoin="round"><circle cx="12" cy="12" r="9"/>'
      '<path d="m15 9-6 6"/><path d="m9 9 6 6"/></svg>';

  /// Builds the full UTF-8 HTML document for an OAuth2 loopback result.
  static String render({
    required bool isSuccess,
    required String title,
    required String message,
    required String closeHint,
    required String langCode,
  }) {
    final safeLang = _escape.convert(langCode.isEmpty ? 'en' : langCode);
    final safeTitle = _escape.convert(title);
    final safeMessage = _escape.convert(message);
    final safeHint = _escape.convert(closeHint);
    final badgeClass = isSuccess ? 'badge success' : 'badge error';
    final badgeIcon = isSuccess ? _checkSvg : _errorSvg;

    return '''<!DOCTYPE html>
<html lang="$safeLang">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>PKScope — $safeTitle</title>
  <style>
    :root {
      --bg: #f6f7fb;
      --card: #ffffff;
      --border: #e5e7eb;
      --text: #1c1b1f;
      --muted: #5c5f6a;
      --accent: #ef5350;
      --success: #16a34a;
      --success-bg: rgba(22, 163, 74, 0.12);
      --error: #dc2626;
      --error-bg: rgba(220, 38, 38, 0.12);
      --shadow: 0 18px 45px rgba(15, 23, 42, 0.08);
    }

    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #111217;
        --card: #1b1d24;
        --border: #2c2f3a;
        --text: #f3f4f6;
        --muted: #9ca3af;
        --accent: #ff6b6b;
        --success: #22c55e;
        --success-bg: rgba(34, 197, 94, 0.16);
        --error: #f87171;
        --error-bg: rgba(248, 113, 113, 0.16);
        --shadow: 0 20px 50px rgba(0, 0, 0, 0.45);
      }
    }

    * { box-sizing: border-box; margin: 0; padding: 0; }

    body {
      min-height: 100vh;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
      background:
        radial-gradient(circle at top right, rgba(239, 83, 80, 0.10), transparent 45%),
        radial-gradient(circle at bottom left, rgba(59, 130, 246, 0.08), transparent 45%),
        var(--bg);
      color: var(--text);
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 24px;
    }

    .card {
      width: 100%;
      max-width: 440px;
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 20px;
      box-shadow: var(--shadow);
      padding: 36px 32px 30px;
      text-align: center;
      animation: rise 260ms ease-out;
    }

    @keyframes rise {
      from { opacity: 0; transform: translateY(8px); }
      to { opacity: 1; transform: translateY(0); }
    }

    .brand {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      font-size: 13px;
      font-weight: 700;
      letter-spacing: 0.04em;
      text-transform: uppercase;
      color: var(--muted);
      margin-bottom: 22px;
    }

    .brand-dot {
      width: 10px;
      height: 10px;
      border-radius: 50%;
      background: var(--accent);
      box-shadow: 0 0 0 3px rgba(239, 83, 80, 0.20);
    }

    .badge {
      width: 72px;
      height: 72px;
      margin: 0 auto 20px;
      border-radius: 50%;
      display: flex;
      align-items: center;
      justify-content: center;
    }

    .badge.success { background: var(--success-bg); color: var(--success); }
    .badge.error { background: var(--error-bg); color: var(--error); }

    h1 {
      font-size: 22px;
      font-weight: 700;
      line-height: 1.3;
      margin-bottom: 10px;
    }

    p.message {
      font-size: 15px;
      line-height: 1.55;
      color: var(--muted);
      margin-bottom: 22px;
    }

    .hint {
      display: inline-block;
      font-size: 13px;
      font-weight: 500;
      color: var(--muted);
      background: var(--bg);
      border: 1px solid var(--border);
      border-radius: 999px;
      padding: 8px 16px;
    }
  </style>
</head>
<body>
  <main class="card" role="status" aria-live="polite">
    <div class="brand"><span class="brand-dot"></span>PKScope &middot; Google Drive</div>
    <div class="$badgeClass">$badgeIcon</div>
    <h1>$safeTitle</h1>
    <p class="message">$safeMessage</p>
    <div class="hint">$safeHint</div>
  </main>
</body>
</html>''';
  }
}
