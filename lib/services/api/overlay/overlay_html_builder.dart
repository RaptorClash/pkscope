import 'dart:convert';

import 'overlay_models.dart';

/// Generates zero-dependency, offline-first HTML/CSS/JS documents for:
/// 1. The Read-Only OBS Browser-Source Overlay (`/overlay` & `/overlay/<id>`)
/// 2. The Visual Drag-&-Drop Overlay Studio (`/overlay/studio`)
class OverlayHtmlBuilder {
  OverlayHtmlBuilder._();

  /// Encodes JSON safely for embedding inside a `<script>` element so values
  /// containing `</script>` or HTML tags can never break out or inject scripts.
  static String safeJsonForScript(Object value) {
    return jsonEncode(value)
        .replaceAll('<', r'\u003c')
        .replaceAll('>', r'\u003e')
        .replaceAll('&', r'\u0026')
        .replaceAll('\u2028', r'\u2028')
        .replaceAll('\u2029', r'\u2029');
  }

  static String _escapeHtml(String raw) {
    return raw
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static String buildOverlayHtml({
    required OverlayProfile profile,
    required String overlayToken,
  }) {
    final profileJson = safeJsonForScript(profile.toJson());
    final tokenJson = safeJsonForScript(overlayToken);
    final safeTitle = _escapeHtml('PKScope Overlay — ${profile.name}');
    final safeCustomCss = profile.customCss.replaceAll('</style', r'<\/style');

    return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>$safeTitle</title>
<style>
  :root {
    --ov-accent: #7c5cff;
    --ov-text: #f8fafc;
    --ov-muted: #94a3b8;
    --ov-card-bg: rgba(16, 20, 32, 0.82);
    --ov-border: rgba(255, 255, 255, 0.14);
    --ov-radius: 14px;
    --ov-blur: 10px;
    --ov-font: 'Segoe UI', system-ui, -apple-system, sans-serif;
  }
  * { box-sizing: border-box; }
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    height: 100%;
    overflow: hidden;
    background: transparent !important;
    font-family: var(--ov-font);
    color: var(--ov-text);
  }
  #stageWrap {
    position: relative;
    width: 100vw;
    height: 100vh;
    overflow: hidden;
  }
  #canvas {
    position: absolute;
    top: 0;
    left: 0;
    transform-origin: top left;
    transition: opacity 0.3s ease;
  }
  #canvas.hidden-paused { opacity: 0; }
  .ov-widget {
    position: absolute;
    display: flex;
    flex-direction: column;
    justify-content: center;
    overflow: hidden;
  }
  .ov-card {
    background: var(--ov-card-bg);
    backdrop-filter: blur(var(--ov-blur));
    -webkit-backdrop-filter: blur(var(--ov-blur));
    border: 1px solid var(--ov-border);
    border-radius: var(--ov-radius);
    padding: 14px 20px;
    box-shadow: 0 12px 32px rgba(0,0,0,0.45);
  }
  .ov-cutout {
    background: transparent !important;
    border: 4px solid var(--ov-accent);
    border-radius: var(--ov-radius);
    box-shadow: 0 0 28px rgba(124, 92, 255, 0.32), inset 0 0 0 1px rgba(255,255,255,0.16);
    pointer-events: none;
  }
  .ov-label {
    font-size: 16px;
    text-transform: uppercase;
    letter-spacing: 1px;
    font-weight: 700;
    color: var(--ov-muted);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .ov-value {
    font-size: 56px;
    font-weight: 800;
    line-height: 1.05;
    font-variant-numeric: tabular-nums;
    transition: transform 0.16s cubic-bezier(.22,1.6,.36,1), color 0.16s;
  }
  .ov-value.bump { transform: scale(1.14); color: #fbbf24; }
  .ov-sub { font-size: 20px; color: var(--ov-muted); margin-top: 4px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .ov-sprite-wrap { align-items: center; text-align: center; padding: 10px; }
  .ov-sprite-img {
    max-width: 100%;
    max-height: calc(100% - 36px);
    object-fit: contain;
    filter: drop-shadow(0 8px 18px rgba(251, 191, 36, 0.35));
  }
  .ov-sprite-img.anim { animation: ovFloat 3.2s ease-in-out infinite; }
  @keyframes ovFloat { 0%, 100% { transform: translateY(0); } 50% { transform: translateY(-6px); } }
  .ov-pill {
    margin-top: 6px;
    padding: 4px 12px;
    border-radius: 999px;
    font-size: 18px;
    font-weight: 700;
    background: rgba(251, 191, 36, 0.18);
    color: #fde68a;
    border: 1px solid rgba(251, 191, 36, 0.4);
    white-space: nowrap;
    max-width: 96%;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .ov-progress-track {
    width: 100%;
    height: 16px;
    border-radius: 999px;
    background: rgba(255,255,255,0.12);
    overflow: hidden;
    margin-top: 10px;
  }
  .ov-progress-fill {
    height: 100%;
    border-radius: 999px;
    background: linear-gradient(90deg, var(--ov-accent), #22d3ee);
    transition: width 0.35s ease;
  }
  .ov-alert {
    position: absolute;
    top: 32px;
    left: 50%;
    transform: translateX(-50%) translateY(-180%);
    background: linear-gradient(135deg, #f59e0b, #ec4899);
    color: #fff;
    padding: 16px 32px;
    border-radius: 999px;
    font-weight: 800;
    font-size: 28px;
    box-shadow: 0 14px 36px rgba(245, 158, 11, 0.5);
    z-index: 9999;
    transition: transform 0.35s cubic-bezier(.22,1.3,.36,1);
    pointer-events: none;
    white-space: nowrap;
  }
  .ov-alert.show { transform: translateX(-50%) translateY(0); }
</style>
<style id="ovCustomCss">$safeCustomCss</style>
</head>
<body>
<div id="stageWrap">
  <div id="canvas"></div>
  <div id="alertBanner" class="ov-alert"></div>
</div>
<script>
(function () {
  var profile = $profileJson;
  var overlayToken = $tokenJson;
  var params = new URLSearchParams(window.location.search);
  var snapshot = { hunts: [], dexes: [] };
  var lastEncounters = null;
  var lastPhaseCount = null;
  var ws = null;
  var reconnectDelay = 800;

  function hexToRgba(hex, alpha) {
    if (!hex || hex.charAt(0) !== '#') return 'rgba(16,20,32,' + alpha + ')';
    var h = hex.slice(1);
    if (h.length === 3) h = h[0]+h[0]+h[1]+h[1]+h[2]+h[2];
    if (h.length < 6) return 'rgba(16,20,32,' + alpha + ')';
    var r = parseInt(h.slice(0,2), 16) || 16;
    var g = parseInt(h.slice(2,4), 16) || 20;
    var b = parseInt(h.slice(4,6), 16) || 32;
    return 'rgba(' + r + ',' + g + ',' + b + ',' + alpha + ')';
  }

  function applyTheme() {
    var t = profile.theme || {};
    var root = document.documentElement.style;
    var accent = params.get('accent') || t.accentColor || '#7c5cff';
    var opacity = params.has('opacity') ? parseFloat(params.get('opacity')) : (typeof t.cardOpacity === 'number' ? t.cardOpacity : 0.82);
    if (isNaN(opacity)) opacity = 0.82;
    opacity = Math.max(0, Math.min(1, opacity));
    root.setProperty('--ov-accent', accent);
    root.setProperty('--ov-text', t.textColor || '#f8fafc');
    root.setProperty('--ov-muted', t.mutedColor || '#94a3b8');
    root.setProperty('--ov-card-bg', hexToRgba(t.cardBgColor || '#101420', opacity));
    root.setProperty('--ov-border', t.borderColor || 'rgba(255,255,255,0.14)');
    root.setProperty('--ov-radius', (typeof t.borderRadius === 'number' ? t.borderRadius : 14) + 'px');
    root.setProperty('--ov-blur', (typeof t.blurPx === 'number' ? t.blurPx : 10) + 'px');
    root.setProperty('--ov-font', t.fontFamily || "'Segoe UI', system-ui, sans-serif");
    var customEl = document.getElementById('ovCustomCss');
    if (customEl) customEl.textContent = profile.customCss || '';
  }

  function fitCanvas() {
    var c = document.getElementById('canvas');
    var cw = profile.canvasWidth || 1920;
    var ch = profile.canvasHeight || 1080;
    c.style.width = cw + 'px';
    c.style.height = ch + 'px';
    var manualScale = parseFloat(params.get('scale'));
    var scale = !isNaN(manualScale) && manualScale > 0
      ? manualScale
      : Math.min(window.innerWidth / cw, window.innerHeight / ch);
    c.style.transform = 'scale(' + scale + ')';
  }

  function pickHunt(binding) {
    var list = snapshot.hunts || [];
    var overrideId = params.get('huntId');
    var want = overrideId || (binding && binding !== 'auto' ? binding : null);
    if (want) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].id === want) return list[i];
      }
    }
    for (var j = 0; j < list.length; j++) {
      if (list[j].status === 'active') return list[j];
    }
    return list[0] || null;
  }

  function pickDex(binding) {
    var list = snapshot.dexes || [];
    var overrideId = params.get('dexId');
    var want = overrideId || (binding && binding !== 'auto' ? binding : null);
    if (want) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].id === want) return list[i];
      }
    }
    return list[0] || null;
  }

  function formatTime(sec) {
    sec = Math.max(0, Math.floor(sec || 0));
    var h = String(Math.floor(sec / 3600)).padStart(2, '0');
    var m = String(Math.floor((sec % 3600) / 60)).padStart(2, '0');
    var s = String(sec % 60).padStart(2, '0');
    return h + ':' + m + ':' + s;
  }

  function liveSeconds(hunt) {
    if (!hunt) return 0;
    var base = hunt.totalTimeSeconds || 0;
    if (hunt.status === 'active' && hunt.timerStartedAtMs) {
      var delta = Math.floor((Date.now() - hunt.timerStartedAtMs) / 1000);
      if (delta > 0) return base + delta;
    }
    return base;
  }

  function calcOddsProb(enc, odds, spawns) {
    if (!odds || odds <= 0 || !enc || enc <= 0) return '0.0';
    var rolls = enc * Math.max(1, spawns || 1);
    var p = 1 - Math.pow(1 - 1 / odds, rolls);
    return (Math.max(0, Math.min(1, p)) * 100).toFixed(1);
  }

  function showAlert(msg) {
    var el = document.getElementById('alertBanner');
    if (!el) return;
    el.textContent = msg;
    el.classList.add('show');
    var dur = (profile.alerts && profile.alerts.alertDurationMs) || 3200;
    clearTimeout(window._ovAlertTimer);
    window._ovAlertTimer = setTimeout(function () { el.classList.remove('show'); }, dur);
  }

  function mk(tag, cls, text) {
    var node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined && text !== null) node.textContent = String(text);
    return node;
  }

  function render(bumpCounter) {
    var canvas = document.getElementById('canvas');
    canvas.innerHTML = '';
    var autoHunt = pickHunt('auto');
    if (profile.theme && profile.theme.autoHideOnPause && autoHunt && autoHunt.status === 'paused') {
      canvas.classList.add('hidden-paused');
    } else {
      canvas.classList.remove('hidden-paused');
    }

    var widgets = (profile.widgets || []).filter(function (w) { return w.visible !== false; });
    widgets.forEach(function (w) {
      var el = document.createElement('div');
      var isCutout = w.type === 'gameCutout' || w.type === 'camCutout';
      el.className = 'ov-widget ' + (isCutout ? 'ov-cutout' : 'ov-card') + (w.type === 'sprite' ? ' ov-sprite-wrap' : '');
      el.style.left = (w.x || 0) + 'px';
      el.style.top = (w.y || 0) + 'px';
      el.style.width = (w.width || 200) + 'px';
      el.style.height = (w.height || 100) + 'px';
      el.style.zIndex = String(w.zIndex || 1);

      var opts = w.options || {};
      var hunt = pickHunt(w.huntBinding);
      var dex = pickDex(w.dexBinding);

      if (isCutout) {
        // Intentionally empty & transparent so game / facecam shines through in OBS
      } else if (w.type === 'sprite') {
        var style = opts.spriteStyle || (profile.theme && profile.theme.spriteStyle) || 'home';
        var src = hunt && hunt.sprites ? (hunt.sprites[style] || hunt.spriteUrl || '') : '';
        if (src) {
          var img = document.createElement('img');
          img.className = 'ov-sprite-img' + ((profile.theme && profile.theme.enableAnimations !== false) ? ' anim' : '');
          img.src = src;
          img.alt = (hunt && hunt.pokemonName) || 'Target';
          img.onerror = function () {
            if (hunt && hunt.sprites && hunt.sprites.fallback && img.src !== hunt.sprites.fallback) {
              img.src = hunt.sprites.fallback;
            }
          };
          el.appendChild(img);
        }
        el.appendChild(mk('div', 'ov-pill', '✨ ' + ((hunt && (hunt.pokemonName || hunt.title)) || (w.label || 'No active hunt'))));
      } else if (w.type === 'counter') {
        el.appendChild(mk('div', 'ov-label', w.label || 'Encounters'));
        var numEl = mk('div', 'ov-value' + (bumpCounter ? ' bump' : ''), hunt ? (hunt.currentEncounters || 0).toLocaleString() : '0');
        numEl.dataset.counter = '1';
        el.appendChild(numEl);
        if (hunt && opts.showTotalEncounters !== false) {
          var subText = 'Total: ' + (hunt.totalEncounters || 0).toLocaleString();
          var secs = liveSeconds(hunt);
          if (opts.showEncountersPerHour && secs >= 60) {
            var rate = Math.round(((hunt.currentEncounters || 0) / secs) * 3600);
            subText += ' • ' + rate + '/h';
          }
          el.appendChild(mk('div', 'ov-sub', subText));
        }
        if (bumpCounter) {
          setTimeout(function () { numEl.classList.remove('bump'); }, 220);
        }
      } else if (w.type === 'odds') {
        el.appendChild(mk('div', 'ov-label', w.label || 'Odds'));
        var oddsVal = hunt ? Math.round(hunt.effectiveTargetOdds || hunt.baseOdds || 4096) : 4096;
        var prob = hunt ? calcOddsProb(hunt.currentEncounters || 0, oddsVal, hunt.spawnsPerEncounter || 1) : '0.0';
        var oddsLine = '1/' + oddsVal.toLocaleString() + (opts.showBinomialOdds !== false ? ' • P(≥1) ' + prob + '%' : '');
        el.appendChild(mk('div', 'ov-value', oddsLine));
        el.lastChild.style.fontSize = Math.min(36, Math.max(18, Math.round((w.height || 100) * 0.34))) + 'px';
      } else if (w.type === 'timer') {
        el.appendChild(mk('div', 'ov-label', w.label || 'Timer'));
        var tEl = mk('div', 'ov-value', formatTime(liveSeconds(hunt)));
        tEl.dataset.timer = w.huntBinding || 'auto';
        tEl.style.fontSize = Math.min(44, Math.max(20, Math.round((w.height || 100) * 0.38))) + 'px';
        el.appendChild(tEl);
      } else if (w.type === 'phases') {
        el.appendChild(mk('div', 'ov-label', w.label || 'Phase'));
        var phaseNum = hunt ? (hunt.phase || 1) : 1;
        var phaseCount = hunt && hunt.phaseHistory ? hunt.phaseHistory.length : 0;
        var pVal = mk('div', 'ov-value', 'Phase #' + phaseNum);
        pVal.style.fontSize = Math.min(40, Math.max(20, Math.round((w.height || 100) * 0.34))) + 'px';
        el.appendChild(pVal);
        if (phaseCount > 0) {
          var latest = hunt.phaseHistory[phaseCount - 1];
          el.appendChild(mk('div', 'ov-sub', phaseCount + ' found • Last: ' + (latest.caughtPokemonName || 'Shiny')));
        }
      } else if (w.type === 'dex') {
        var row = document.createElement('div');
        row.style.display = 'flex';
        row.style.justifyContent = 'space-between';
        row.style.alignItems = 'center';
        var caught = dex ? (dex.displayCaught || 0) : 0;
        var total = dex ? (dex.totalCount || 0) : 0;
        var pct = total > 0 ? ((caught / total) * 100).toFixed(1) : '0.0';
        var dexLabel = dex ? (dex.title + ' — ' + caught + ' / ' + total) : (w.label || 'Living Dex');
        row.appendChild(mk('div', 'ov-label', dexLabel));
        row.appendChild(mk('div', 'ov-label', pct + '%'));
        el.appendChild(row);
        var track = mk('div', 'ov-progress-track');
        var fill = mk('div', 'ov-progress-fill');
        fill.style.width = Math.min(100, Math.max(0, parseFloat(pct))) + '%';
        track.appendChild(fill);
        el.appendChild(track);
      } else if (w.type === 'image') {
        var imgUrl = opts.imageUrl || '';
        if (imgUrl && /^(https?:\\/\\/|\\/overlay\\/sprite\\/)/.test(imgUrl)) {
          var logo = document.createElement('img');
          logo.src = imgUrl;
          logo.alt = w.label || 'Image';
          logo.style.width = '100%';
          logo.style.height = '100%';
          logo.style.objectFit = 'contain';
          el.appendChild(logo);
        } else {
          el.appendChild(mk('div', 'ov-label', w.label || 'Logo'));
        }
      } else {
        var txt = mk('div', '', w.label || '');
        txt.style.fontWeight = '800';
        txt.style.fontSize = (opts.fontSize || 30) + 'px';
        txt.style.textAlign = opts.textAlign || 'center';
        el.appendChild(txt);
      }

      canvas.appendChild(el);
    });
  }

  function loadSnapshot(triggerAlerts) {
    return fetch('/overlay/api/snapshot?token=' + encodeURIComponent(overlayToken))
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (!data) return;
        snapshot = data;
        var h = pickHunt('auto');
        var bump = false;
        if (triggerAlerts && h && profile.alerts) {
          if (profile.alerts.enableCounterBump && lastEncounters !== null && h.currentEncounters > lastEncounters) {
            bump = true;
          }
          var pCount = (h.phaseHistory || []).length;
          if (profile.alerts.enablePhaseAlert && lastPhaseCount !== null && pCount > lastPhaseCount) {
            var latest = h.phaseHistory[pCount - 1];
            showAlert('✨ PHASE ' + (latest.phaseNumber || h.phase) + ' SHINY! — ' + (latest.caughtPokemonName || 'Shiny'));
          }
          lastEncounters = h.currentEncounters;
          lastPhaseCount = pCount;
        } else if (h) {
          lastEncounters = h.currentEncounters;
          lastPhaseCount = (h.phaseHistory || []).length;
        }
        render(bump);
      })
      .catch(function () {});
  }

  function connectWs() {
    var proto = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
    var url = proto + '//' + window.location.host + '/overlay/ws?token=' + encodeURIComponent(overlayToken);
    try {
      ws = new WebSocket(url);
      ws.onopen = function () { reconnectDelay = 800; };
      ws.onmessage = function (ev) {
        try {
          var frame = JSON.parse(ev.data);
          if (frame.type === 'overlay_config_updated') {
            if (!frame.payload || !frame.payload.profileId || frame.payload.profileId === profile.id) {
              window.location.reload();
              return;
            }
          }
          loadSnapshot(true);
        } catch (_) {}
      };
      ws.onclose = function () {
        setTimeout(connectWs, reconnectDelay);
        reconnectDelay = Math.min(10000, reconnectDelay * 1.5);
      };
      ws.onerror = function () { try { ws.close(); } catch (_) {} };
    } catch (_) {
      setTimeout(connectWs, reconnectDelay);
    }
  }

  setInterval(function () {
    document.querySelectorAll('[data-timer]').forEach(function (el) {
      var h = pickHunt(el.dataset.timer);
      el.textContent = formatTime(liveSeconds(h));
    });
  }, 1000);

  window.addEventListener('resize', fitCanvas);
  applyTheme();
  fitCanvas();
  loadSnapshot(false);
  connectWs();
})();
</script>
</body>
</html>''';
  }

  /// Builds the standalone visual drag-&-drop Overlay Studio HTML shell.
  ///
  /// Security: No secrets are embedded in the HTML body. When launched from
  /// PKScope, the editor reads `#editorToken=<apiToken>` and `#overlayToken=<ovlToken>`
  /// from the URL fragment (never sent to the server in HTTP logs) and immediately
  /// strips them from the address bar via `history.replaceState`.
  static String buildStudioHtml() {
    return r'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>PKScope — OBS Overlay Studio</title>
<style>
  :root {
    --bg: #0f1117; --panel: #171a23; --panel-2: #1f2432; --border: #2c3347;
    --text: #eef2ff; --muted: #9aa4bf; --accent: #7c5cff; --accent-2: #22d3ee;
    --gold: #fbbf24; --green: #34d399; --danger: #f87171;
  }
  * { box-sizing: border-box; }
  body { margin: 0; font-family: 'Segoe UI', system-ui, sans-serif; background: var(--bg); color: var(--text); height: 100vh; display: flex; flex-direction: column; overflow: hidden; }
  .top { display: flex; align-items: center; justify-content: space-between; padding: 10px 16px; background: #12151e; border-bottom: 1px solid var(--border); gap: 10px; flex-wrap: wrap; }
  .brand { font-weight: 800; font-size: 15px; display: flex; align-items: center; gap: 8px; }
  .badge { background: linear-gradient(135deg, var(--accent), var(--accent-2)); color: #0b0e14; font-size: 10px; padding: 2px 8px; border-radius: 999px; font-weight: 800; }
  .studio { flex: 1; display: grid; grid-template-columns: 260px 1fr 330px; min-height: 0; }
  .side, .insp { background: var(--panel); padding: 14px; overflow-y: auto; display: flex; flex-direction: column; gap: 12px; }
  .side { border-right: 1px solid var(--border); }
  .insp { border-left: 1px solid var(--border); }
  .label { font-size: 11px; text-transform: uppercase; letter-spacing: 0.8px; color: var(--muted); font-weight: 700; margin-bottom: 4px; }
  .btn { background: var(--panel-2); color: var(--text); border: 1px solid var(--border); padding: 6px 10px; border-radius: 8px; font-size: 12px; font-weight: 600; cursor: pointer; }
  .btn:hover:not(:disabled) { border-color: var(--accent); }
  .btn.primary { background: var(--accent); border-color: var(--accent); color: #fff; }
  .btn.active { background: rgba(34,211,238,0.18); border-color: var(--accent-2); color: var(--accent-2); }
  .btn:disabled { opacity: 0.4; cursor: not-allowed; }
  .chip { display: flex; justify-content: space-between; align-items: center; background: var(--panel-2); border: 1px solid var(--border); padding: 6px 9px; border-radius: 8px; font-size: 12px; margin-bottom: 5px; }
  .profile-btn { width: 100%; text-align: left; background: var(--panel-2); border: 1px solid var(--border); color: var(--text); padding: 8px 10px; border-radius: 8px; cursor: pointer; margin-bottom: 6px; font-size: 12.5px; }
  .profile-btn.active { border-color: var(--accent); background: rgba(124,92,255,0.16); }
  .center { display: flex; flex-direction: column; min-width: 0; background: #0a0c11; }
  .bar { display: flex; flex-wrap: wrap; gap: 6px; padding: 8px 12px; background: #131620; border-bottom: 1px solid var(--border); align-items: center; justify-content: space-between; }
  .viewport { flex: 1; display: flex; align-items: center; justify-content: center; overflow: auto; padding: 20px; }
  #canvas { position: relative; border: 1px dashed #3f4865; transform-origin: center center; overflow: hidden; user-select: none; box-shadow: 0 20px 50px rgba(0,0,0,0.65); }
  #canvas.sim-bg { background: linear-gradient(135deg, #0d2b2a, #102a43, #1a1b3a); }
  #canvas.checker { background-color: #161922; background-image: linear-gradient(45deg,#1d2230 25%,transparent 25%),linear-gradient(-45deg,#1d2230 25%,transparent 25%),linear-gradient(45deg,transparent 75%,#1d2230 75%),linear-gradient(-45deg,transparent 75%,#1d2230 75%); background-size: 24px 24px; background-position: 0 0,0 12px,12px -12px,-12px 0; }
  .w { position: absolute; cursor: grab; display: flex; flex-direction: column; justify-content: center; padding: 10px 14px; border-radius: 14px; background: rgba(16,20,32,0.82); border: 1px solid rgba(255,255,255,0.16); color: #f8fafc; overflow: hidden; }
  .w.cutout { background: rgba(0,0,0,0.16); border: 4px solid var(--accent); align-items: center; text-align: center; }
  .w.sel { outline: 3px solid var(--accent-2); outline-offset: 2px; z-index: 999 !important; }
  .handle { position: absolute; right: 0; bottom: 0; width: 18px; height: 18px; background: var(--accent-2); border-radius: 4px 0 0 0; cursor: nwse-resize; }
  .field { display: flex; flex-direction: column; gap: 4px; }
  .field label { font-size: 11.5px; color: var(--muted); }
  .field input, .field select, .field textarea { background: #10131b; border: 1px solid var(--border); color: var(--text); padding: 6px 8px; border-radius: 7px; font-size: 12px; }
  .field textarea { font-family: ui-monospace, Consolas, monospace; min-height: 110px; }
  .url { background: #0d1017; border: 1px solid var(--border); padding: 8px; border-radius: 8px; font-family: ui-monospace, Consolas, monospace; font-size: 11px; color: #93c5fd; word-break: break-all; }
  .toast { position: fixed; bottom: 16px; right: 16px; background: var(--green); color: #052e16; font-weight: 700; padding: 10px 14px; border-radius: 9px; opacity: 0; transition: 0.2s; pointer-events: none; }
  .toast.show { opacity: 1; }
</style>
</head>
<body>
<div class="top">
  <div class="brand">PKScope <span class="badge">OVERLAY STUDIO</span></div>
  <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
    <button class="btn" id="btnUndo" disabled>Undo</button>
    <button class="btn" id="btnRedo" disabled>Redo</button>
    <button class="btn" id="btnBg">Game Preview: ON</button>
    <button class="btn" id="btnCopyUrl">Copy OBS URL</button>
    <button class="btn primary" id="btnSave">Save &amp; Sync Live</button>
  </div>
</div>
<div class="studio">
  <div class="side">
    <div>
      <div class="label">Profiles</div>
      <div id="profileList"></div>
      <button class="btn" style="width:100%;" id="btnNewProfile">+ New Profile</button>
    </div>
    <div>
      <div class="label">Add Modules</div>
      <div id="modulePalette"></div>
    </div>
  </div>
  <div class="center">
    <div class="bar">
      <span id="meta" style="font-size:12px;color:var(--muted);">Loading profiles...</span>
      <span style="font-size:11px;color:var(--muted);">Drag to move • Corner to resize • Arrows to nudge</span>
    </div>
    <div class="viewport"><div id="canvas" class="sim-bg"></div></div>
  </div>
  <div class="insp">
    <div class="field"><label>Profile Name</label><input id="profName" type="text" /></div>
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
      <div class="field"><label>Width</label><input id="profW" type="number" /></div>
      <div class="field"><label>Height</label><input id="profH" type="number" /></div>
    </div>
    <div class="field"><label>Theme Preset</label>
      <select id="themePreset">
        <option value="darkGlass">Dark Glass</option>
        <option value="neonCyber">Neon Cyber</option>
        <option value="retroGb">Retro Game Boy</option>
        <option value="lightFrost">Light Frost</option>
        <option value="ultraMinimal">Ultra Minimal</option>
      </select>
    </div>
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
      <div class="field"><label>Accent</label><input id="colAccent" type="color" value="#7c5cff" /></div>
      <div class="field"><label>Text</label><input id="colText" type="color" value="#f8fafc" /></div>
    </div>
    <div class="field"><label>Card Opacity</label><input id="rngOpacity" type="range" min="0" max="1" step="0.02" value="0.82" /></div>
    <div class="field"><label>Border Radius</label><input id="rngRadius" type="range" min="0" max="48" value="14" /></div>
    <div class="field"><label>Sprite Style</label>
      <select id="selSprite"><option value="home">HOME</option><option value="artwork">Official Artwork</option><option value="pixel">Pixel</option></select>
    </div>
    <div id="selBox" style="display:none;border-top:1px solid var(--border);padding-top:10px;">
      <div class="label">Selected Widget</div>
      <div class="field"><label>Label</label><input id="selLabel" type="text" /></div>
      <div style="display:flex;gap:8px;margin-top:8px;">
        <button class="btn" id="btnDup" style="flex:1;">Duplicate</button>
        <button class="btn" id="btnDel" style="flex:1;color:var(--danger);border-color:var(--danger);">Delete</button>
      </div>
    </div>
    <div class="field"><label>Custom CSS</label><textarea id="customCss"></textarea></div>
    <div class="field"><label>Read-Only OBS URL</label><div class="url" id="obsUrl">-</div></div>
    <div style="display:flex;gap:8px;">
      <button class="btn" id="btnExport" style="flex:1;">Export JSON</button>
      <button class="btn" id="btnDeleteProf" style="color:var(--danger);border-color:var(--danger);">Delete</button>
    </div>
  </div>
</div>
<div id="toast" class="toast"></div>
<script>
(function () {
  var hash = new URLSearchParams((window.location.hash || '').replace(/^#/, ''));
  var apiToken = hash.get('editorToken') || '';
  var overlayToken = hash.get('overlayToken') || '';
  if (window.location.hash) {
    try { window.history.replaceState(null, '', window.location.pathname); } catch (_) {}
  }

  var profiles = [];
  var active = null;
  var selectedId = null;
  var undoStack = [];
  var redoStack = [];
  var simBg = true;

  var MODULES = [
    ['sprite', 'Target Sprite'], ['counter', 'Encounter Counter'], ['odds', 'Odds & P(>=1)'],
    ['timer', 'Live Timer'], ['phases', 'Phase History'], ['dex', 'Dex Progress'],
    ['gameCutout', 'Game Cutout'], ['camCutout', 'Facecam Cutout'], ['text', 'Custom Text'], ['image', 'Custom Logo']
  ];

  function toast(msg) {
    var t = document.getElementById('toast');
    t.textContent = msg; t.classList.add('show');
    clearTimeout(window._tt); window._tt = setTimeout(function () { t.classList.remove('show'); }, 2400);
  }

  function pushUndo() {
    if (!active) return;
    undoStack.push(JSON.stringify(active));
    if (undoStack.length > 30) undoStack.shift();
    redoStack = [];
    syncUndoBtns();
  }
  function syncUndoBtns() {
    document.getElementById('btnUndo').disabled = undoStack.length === 0;
    document.getElementById('btnRedo').disabled = redoStack.length === 0;
  }

  function authHeaders() {
    return { 'Authorization': 'Bearer ' + apiToken, 'Content-Type': 'application/json' };
  }

  function updateObsUrl() {
    if (!active) return;
    var url = window.location.origin + '/overlay/' + active.id + (overlayToken ? ('?token=' + encodeURIComponent(overlayToken)) : '');
    document.getElementById('obsUrl').textContent = url;
  }

  function renderPalette() {
    var root = document.getElementById('modulePalette');
    root.innerHTML = '';
    MODULES.forEach(function (pair) {
      var chip = document.createElement('div');
      chip.className = 'chip';
      var span = document.createElement('span');
      span.textContent = pair[1];
      var b = document.createElement('button');
      b.className = 'btn';
      b.textContent = '+ Add';
      b.onclick = function () {
        if (!active) return;
        pushUndo();
        var w = { id: 'w_' + Date.now(), type: pair[0], label: pair[1], x: 40, y: 40, width: pair[0] === 'gameCutout' ? 600 : 320, height: pair[0] === 'gameCutout' ? 400 : 120, zIndex: (active.widgets || []).length + 1, visible: true };
        active.widgets.push(w);
        selectedId = w.id;
        renderCanvas(); syncInspector();
      };
      chip.appendChild(span); chip.appendChild(b); root.appendChild(chip);
    });
  }

  function renderProfileList() {
    var root = document.getElementById('profileList');
    root.innerHTML = '';
    profiles.forEach(function (p) {
      var b = document.createElement('button');
      b.className = 'profile-btn' + (active && active.id === p.id ? ' active' : '');
      b.textContent = p.name + ' (' + p.canvasWidth + '×' + p.canvasHeight + ')';
      b.onclick = function () { active = JSON.parse(JSON.stringify(p)); selectedId = null; undoStack = []; redoStack = []; syncUndoBtns(); renderProfileList(); syncInspector(); renderCanvas(); };
      root.appendChild(b);
    });
  }

  function syncInspector() {
    if (!active) return;
    document.getElementById('profName').value = active.name || '';
    document.getElementById('profW').value = active.canvasWidth || 1920;
    document.getElementById('profH').value = active.canvasHeight || 1080;
    document.getElementById('themePreset').value = (active.theme && active.theme.preset) || 'darkGlass';
    document.getElementById('colAccent').value = (active.theme && active.theme.accentColor) || '#7c5cff';
    document.getElementById('colText').value = (active.theme && active.theme.textColor) || '#f8fafc';
    document.getElementById('rngOpacity').value = (active.theme && active.theme.cardOpacity) ?? 0.82;
    document.getElementById('rngRadius').value = (active.theme && active.theme.borderRadius) ?? 14;
    document.getElementById('selSprite').value = (active.theme && active.theme.spriteStyle) || 'home';
    document.getElementById('customCss').value = active.customCss || '';
    document.getElementById('meta').textContent = active.name + ' • ' + active.canvasWidth + '×' + active.canvasHeight;
    var w = (active.widgets || []).find(function (x) { return x.id === selectedId; });
    document.getElementById('selBox').style.display = w ? 'block' : 'none';
    if (w) document.getElementById('selLabel').value = w.label || '';
    updateObsUrl();
  }

  function renderCanvas() {
    var c = document.getElementById('canvas');
    if (!active) { c.innerHTML = ''; return; }
    var cw = active.canvasWidth || 1920;
    var ch = active.canvasHeight || 1080;
    var vp = c.parentElement;
    var scale = Math.min(1, (vp.clientWidth - 40) / cw, (vp.clientHeight - 40) / ch);
    scale = Math.max(0.18, scale);
    c.style.width = cw + 'px';
    c.style.height = ch + 'px';
    c.style.transform = 'scale(' + scale + ')';
    c.className = simBg ? 'sim-bg' : 'checker';
    c.innerHTML = '';

    (active.widgets || []).forEach(function (w) {
      var el = document.createElement('div');
      var isCut = w.type === 'gameCutout' || w.type === 'camCutout';
      el.className = 'w' + (isCut ? ' cutout' : '') + (selectedId === w.id ? ' sel' : '');
      el.style.left = w.x + 'px'; el.style.top = w.y + 'px';
      el.style.width = w.width + 'px'; el.style.height = w.height + 'px';
      el.style.borderRadius = ((active.theme && active.theme.borderRadius) ?? 14) + 'px';
      el.style.color = (active.theme && active.theme.textColor) || '#f8fafc';
      el.style.borderColor = isCut ? ((active.theme && active.theme.accentColor) || '#7c5cff') : 'rgba(255,255,255,0.2)';
      var title = document.createElement('div');
      title.style.fontWeight = '800'; title.style.fontSize = '24px';
      title.textContent = w.label || w.type;
      el.appendChild(title);
      var handle = document.createElement('div');
      handle.className = 'handle';
      el.appendChild(handle);

      el.onmousedown = function (e) {
        e.stopPropagation();
        selectedId = w.id; syncInspector(); renderCanvas();
        var isRes = e.target === handle;
        var sx = e.clientX, sy = e.clientY, ox = w.x, oy = w.y, ow = w.width, oh = w.height;
        var moved = false;
        function mm(ev) {
          if (!moved) { pushUndo(); moved = true; }
          var dx = (ev.clientX - sx) / scale, dy = (ev.clientY - sy) / scale;
          if (isRes) {
            w.width = Math.max(60, Math.round((ow + dx) / 10) * 10);
            w.height = Math.max(40, Math.round((oh + dy) / 10) * 10);
          } else {
            w.x = Math.max(0, Math.round((ox + dx) / 10) * 10);
            w.y = Math.max(0, Math.round((oy + dy) / 10) * 10);
          }
          renderCanvas();
        }
        function mu() { window.removeEventListener('mousemove', mm); window.removeEventListener('mouseup', mu); }
        window.addEventListener('mousemove', mm); window.addEventListener('mouseup', mu);
      };
      c.appendChild(el);
    });
  }

  function loadProfiles() {
    if (!apiToken) {
      document.getElementById('meta').textContent = 'Open Studio from PKScope Settings to enable saving.';
      return;
    }
    fetch('/api/overlay/profiles', { headers: authHeaders() })
      .then(function (r) { if (!r.ok) throw new Error('Unauthorized'); return r.json(); })
      .then(function (d) {
        profiles = d.profiles || [];
        if (profiles.length) active = JSON.parse(JSON.stringify(profiles[0]));
        renderProfileList(); syncInspector(); renderCanvas();
      })
      .catch(function () { toast('Auth failed — reopen from PKScope Settings.'); });
  }

  document.getElementById('btnSave').onclick = function () {
    if (!active || !apiToken) return toast('Open from PKScope to save.');
    active.name = document.getElementById('profName').value || active.name;
    active.canvasWidth = parseInt(document.getElementById('profW').value, 10) || active.canvasWidth;
    active.canvasHeight = parseInt(document.getElementById('profH').value, 10) || active.canvasHeight;
    active.theme = Object.assign({}, active.theme, {
      preset: document.getElementById('themePreset').value,
      accentColor: document.getElementById('colAccent').value,
      textColor: document.getElementById('colText').value,
      cardOpacity: parseFloat(document.getElementById('rngOpacity').value),
      borderRadius: parseFloat(document.getElementById('rngRadius').value),
      spriteStyle: document.getElementById('selSprite').value
    });
    active.customCss = document.getElementById('customCss').value;
    fetch('/api/overlay/profiles/' + encodeURIComponent(active.id), {
      method: 'PUT', headers: authHeaders(), body: JSON.stringify(active)
    }).then(function (r) { return r.json(); }).then(function (saved) {
      var idx = profiles.findIndex(function (p) { return p.id === saved.id; });
      if (idx >= 0) profiles[idx] = saved; else profiles.push(saved);
      active = JSON.parse(JSON.stringify(saved));
      renderProfileList(); syncInspector(); renderCanvas();
      toast('Saved & pushed live to OBS!');
    }).catch(function () { toast('Save failed.'); });
  };

  document.getElementById('btnNewProfile').onclick = function () {
    var slug = 'custom-' + Math.floor(Math.random() * 9000 + 1000);
    active = { id: slug, name: 'Custom Overlay', canvasWidth: 1920, canvasHeight: 1080, canvasMode: 'stream16x9', theme: {}, widgets: [], customCss: '', alerts: {} };
    profiles.push(active); renderProfileList(); syncInspector(); renderCanvas();
  };
  document.getElementById('btnDeleteProf').onclick = function () {
    if (!active || !apiToken) return;
    fetch('/api/overlay/profiles/' + encodeURIComponent(active.id), { method: 'DELETE', headers: authHeaders() })
      .then(function () { loadProfiles(); toast('Profile deleted.'); });
  };
  document.getElementById('btnUndo').onclick = function () {
    if (!undoStack.length) return;
    redoStack.push(JSON.stringify(active)); active = JSON.parse(undoStack.pop());
    syncUndoBtns(); syncInspector(); renderCanvas();
  };
  document.getElementById('btnRedo').onclick = function () {
    if (!redoStack.length) return;
    undoStack.push(JSON.stringify(active)); active = JSON.parse(redoStack.pop());
    syncUndoBtns(); syncInspector(); renderCanvas();
  };
  document.getElementById('btnBg').onclick = function () {
    simBg = !simBg; this.textContent = simBg ? 'Game Preview: ON' : 'Transparency: ON'; renderCanvas();
  };
  document.getElementById('btnCopyUrl').onclick = function () {
    var u = document.getElementById('obsUrl').textContent;
    if (navigator.clipboard) navigator.clipboard.writeText(u).catch(function () {});
    toast('OBS URL copied!');
  };
  document.getElementById('btnExport').onclick = function () {
    if (!active) return;
    var txt = JSON.stringify(active, null, 2);
    if (navigator.clipboard) navigator.clipboard.writeText(txt).catch(function () {});
    toast('Profile JSON copied to clipboard!');
  };
  document.getElementById('selLabel').oninput = function () {
    var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
    if (w) { w.label = this.value; renderCanvas(); }
  };
  document.getElementById('btnDup').onclick = function () {
    var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
    if (!w) return; pushUndo();
    var copy = Object.assign({}, w, { id: 'w_' + Date.now(), x: w.x + 30, y: w.y + 30 });
    active.widgets.push(copy); selectedId = copy.id; renderCanvas(); syncInspector();
  };
  document.getElementById('btnDel').onclick = function () {
    if (!active || !selectedId) return; pushUndo();
    active.widgets = active.widgets.filter(function (x) { return x.id !== selectedId; });
    selectedId = null; renderCanvas(); syncInspector();
  };
  window.addEventListener('keydown', function (e) {
    if (!active || !selectedId || ['INPUT','TEXTAREA','SELECT'].includes(document.activeElement.tagName)) return;
    var w = active.widgets.find(function (x) { return x.id === selectedId; });
    if (!w) return;
    var step = e.shiftKey ? 20 : 4;
    if (e.key === 'ArrowLeft') w.x = Math.max(0, w.x - step);
    else if (e.key === 'ArrowRight') w.x += step;
    else if (e.key === 'ArrowUp') w.y = Math.max(0, w.y - step);
    else if (e.key === 'ArrowDown') w.y += step;
    else return;
    e.preventDefault(); renderCanvas();
  });
  window.addEventListener('resize', renderCanvas);
  renderPalette();
  loadProfiles();
})();
</script>
</body>
</html>''';
  }
}
