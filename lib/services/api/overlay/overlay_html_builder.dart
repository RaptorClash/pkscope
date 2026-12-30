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
    --ov-over-odds: #f59e0b;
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
  #backdropLayer {
    position: absolute;
    inset: 0;
    pointer-events: none;
    z-index: 0;
  }
  #confettiLayer {
    position: absolute;
    inset: 0;
    pointer-events: none;
    overflow: hidden;
    z-index: 9998;
  }
  .ov-confetti {
    position: absolute;
    top: -16px;
    width: 10px;
    height: 14px;
    border-radius: 2px;
    animation: ovConfettiFall 2.4s ease-out forwards;
  }
  @keyframes ovConfettiFall {
    0% { transform: translateY(0) rotate(0deg); opacity: 1; }
    100% { transform: translateY(1120px) rotate(680deg); opacity: 0; }
  }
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
    padding: 10px 16px;
    box-shadow: 0 12px 32px rgba(0,0,0,0.45);
  }
  .ov-cutout {
    background: transparent !important;
    border: 4px solid var(--ov-accent);
    border-radius: var(--ov-radius);
    box-shadow: 0 0 28px color-mix(in srgb, var(--ov-accent) 34%, transparent), inset 0 0 0 1px rgba(255,255,255,0.16);
    pointer-events: none;
  }
  .ov-label {
    font-size: 14px;
    text-transform: uppercase;
    letter-spacing: 0.9px;
    font-weight: 700;
    color: var(--ov-muted);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .ov-value {
    font-size: 48px;
    font-weight: 800;
    line-height: 1.06;
    font-variant-numeric: tabular-nums;
    transition: transform 0.16s cubic-bezier(.22,1.6,.36,1), color 0.2s ease;
  }
  .ov-value.bump { transform: scale(1.14); color: #fbbf24; }
  .ov-value.over-odds { color: var(--ov-over-odds); }
  .ov-value.double-over {
    color: var(--ov-over-odds);
    text-shadow: 0 0 16px color-mix(in srgb, var(--ov-over-odds) 65%, transparent);
    animation: ovOverPulse 1.8s ease-in-out infinite;
  }
  @keyframes ovOverPulse { 0%, 100% { opacity: 1; } 50% { opacity: 0.78; } }
  .ov-sub { font-size: 16px; color: var(--ov-muted); margin-top: 3px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .ov-sprite-wrap { align-items: center; text-align: center; padding: 10px; }
  .ov-sprite-img {
    max-width: 100%;
    max-height: calc(100% - 34px);
    object-fit: contain;
    filter: drop-shadow(0 8px 18px rgba(251, 191, 36, 0.35));
  }
  .ov-sprite-img.anim { animation: ovFloat 3.2s ease-in-out infinite; }
  @keyframes ovFloat { 0%, 100% { transform: translateY(0); } 50% { transform: translateY(-6px); } }
  .ov-pill {
    margin-top: 6px;
    padding: 4px 12px;
    border-radius: 999px;
    font-size: 16px;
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
    margin-top: 8px;
  }
  .ov-progress-fill {
    height: 100%;
    border-radius: 999px;
    background: linear-gradient(90deg, var(--ov-accent), #22d3ee);
    transition: width 0.35s ease;
  }
  .ov-live-list {
    display: flex;
    align-items: center;
    gap: 10px;
    margin-top: 4px;
    overflow: hidden;
  }
  .ov-live-chip {
    display: flex;
    align-items: center;
    gap: 6px;
    padding: 4px 10px;
    border-radius: 10px;
    background: rgba(255,255,255,0.08);
    border: 1px solid rgba(255,255,255,0.12);
    font-size: 15px;
    font-weight: 700;
    white-space: nowrap;
  }
  .ov-live-chip.shiny {
    background: rgba(251, 191, 36, 0.2);
    border-color: rgba(251, 191, 36, 0.65);
    color: #fef08a;
  }
  .ov-live-chip.inactive { opacity: 0.45; }
  .ov-live-chip img { width: 34px; height: 34px; object-fit: contain; }
  .ov-alert {
    position: absolute;
    top: 32px;
    left: 50%;
    transform: translateX(-50%) translateY(-200%);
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
  .ov-alert.caught {
    background: linear-gradient(135deg, #10b981, #fbbf24, #ec4899);
  }
  .ov-alert.show { transform: translateX(-50%) translateY(0); }
  .ov-auth-error {
    position: fixed;
    bottom: 14px;
    right: 14px;
    background: rgba(185, 28, 28, 0.92);
    color: #fff;
    padding: 8px 14px;
    border-radius: 10px;
    font-size: 13px;
    font-weight: 700;
    z-index: 10000;
  }
</style>
<style id="ovCustomCss"></style>
</head>
<body>
<div id="stageWrap">
  <div id="canvas">
    <div id="backdropLayer"></div>
  </div>
  <div id="confettiLayer"></div>
  <div id="alertBanner" class="ov-alert"></div>
</div>
<script>
(function () {
  var profile = $profileJson;
  var overlayToken = $tokenJson;
  var params = new URLSearchParams(window.location.search);
  var snapshot = { hunts: [], dexes: [], trackerFocus: [] };
  var lastEncountersByHunt = {};
  var lastPhaseCountByHunt = {};
  var lastStatusByHunt = {};
  var sessionBaselineByHunt = {};
  var widgetNodes = {};
  var ws = null;
  var authRevoked = false;
  var reconnectDelay = 800;

  var PRESETS = {
    darkGlass: { accentColor: '#7c5cff', textColor: '#f8fafc', mutedColor: '#94a3b8', cardBgColor: '#101420', borderColor: 'rgba(255,255,255,0.14)', cardOpacity: 0.82, blurPx: 10, borderRadius: 14 },
    neonCyber: { accentColor: '#22d3ee', textColor: '#ecfeff', mutedColor: '#67e8f9', cardBgColor: '#090c1a', borderColor: 'rgba(34,211,238,0.55)', cardOpacity: 0.86, blurPx: 12, borderRadius: 10 },
    retroGb: { accentColor: '#8bac0f', textColor: '#9bbc0f', mutedColor: '#8bac0f', cardBgColor: '#0f380f', borderColor: 'rgba(139,172,15,0.8)', cardOpacity: 0.94, blurPx: 0, borderRadius: 4 },
    lightFrost: { accentColor: '#4f46e5', textColor: '#0f172a', mutedColor: '#475569', cardBgColor: '#f8fafc', borderColor: 'rgba(15,23,42,0.16)', cardOpacity: 0.88, blurPx: 14, borderRadius: 16 },
    ultraMinimal: { accentColor: '#ffffff', textColor: '#ffffff', mutedColor: '#cbd5e1', cardBgColor: '#000000', borderColor: 'rgba(255,255,255,0.0)', cardOpacity: 0.28, blurPx: 0, borderRadius: 8 }
  };

  var SAFE_COLOR = /^(#[0-9a-fA-F]{3,8}|rgba?\\(\\s*\\d{1,3}\\s*,\\s*\\d{1,3}\\s*,\\s*\\d{1,3}\\s*(,\\s*(0|1|0?\\.\\d+)\\s*)?\\)|transparent)\$/;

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

  function resolvedTheme() {
    var t = profile.theme || {};
    var preset = PRESETS[t.preset] || PRESETS.darkGlass;
    return Object.assign({}, preset, t);
  }

  function applyTheme() {
    var t = resolvedTheme();
    var root = document.documentElement.style;
    var qAccent = params.get('accent');
    var accent = (qAccent && SAFE_COLOR.test(qAccent.trim())) ? qAccent.trim() : (t.accentColor || '#7c5cff');
    var opacity = params.has('opacity') ? parseFloat(params.get('opacity')) : (typeof t.cardOpacity === 'number' ? t.cardOpacity : 0.82);
    if (isNaN(opacity)) opacity = 0.82;
    opacity = Math.max(0, Math.min(1, opacity));
    root.setProperty('--ov-accent', accent);
    root.setProperty('--ov-text', t.textColor || '#f8fafc');
    root.setProperty('--ov-muted', t.mutedColor || '#94a3b8');
    root.setProperty('--ov-card-bg', hexToRgba(t.cardBgColor || '#101420', opacity));
    root.setProperty('--ov-border', t.borderColor || 'rgba(255,255,255,0.14)');
    root.setProperty('--ov-over-odds', t.overOddsColor || '#f59e0b');
    root.setProperty('--ov-radius', (typeof t.borderRadius === 'number' ? t.borderRadius : 14) + 'px');
    root.setProperty('--ov-blur', (typeof t.blurPx === 'number' ? t.blurPx : 10) + 'px');
    root.setProperty('--ov-font', t.fontFamily || "'Segoe UI', system-ui, sans-serif");
    var customEl = document.getElementById('ovCustomCss');
    if (customEl) customEl.textContent = profile.customCss || '';
    renderBackdropMask();
  }

  function renderBackdropMask() {
    var layer = document.getElementById('backdropLayer');
    if (!layer) return;
    var t = resolvedTheme();
    var bd = (t.canvasBackdrop || 'transparent').trim();
    if (!bd || bd === 'transparent') {
      layer.style.display = 'none';
      layer.style.background = 'transparent';
      layer.style.webkitMaskImage = 'none';
      layer.style.maskImage = 'none';
      return;
    }
    var cw = profile.canvasWidth || 1920;
    var ch = profile.canvasHeight || 1080;
    var radius = typeof t.borderRadius === 'number' ? t.borderRadius : 14;
    var holes = (profile.widgets || [])
      .filter(function (w) { return w.visible !== false && (w.type === 'gameCutout' || w.type === 'camCutout'); })
      .map(function (w) {
        return '<rect x="' + (w.x || 0) + '" y="' + (w.y || 0) + '" width="' + (w.width || 0) + '" height="' + (w.height || 0) + '" rx="' + radius + '" ry="' + radius + '" fill="black"/>';
      }).join('');
    var svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + cw + ' ' + ch + '" width="' + cw + '" height="' + ch + '">' +
      '<rect width="100%" height="100%" fill="white"/>' + holes + '</svg>';
    var maskUrl = 'url("data:image/svg+xml;utf8,' + encodeURIComponent(svg) + '")';
    layer.style.display = 'block';
    layer.style.background = bd;
    layer.style.webkitMaskImage = maskUrl;
    layer.style.maskImage = maskUrl;
    layer.style.webkitMaskRepeat = 'no-repeat';
    layer.style.maskRepeat = 'no-repeat';
    layer.style.webkitMaskSize = '100% 100%';
    layer.style.maskSize = '100% 100%';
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
    if (want && /^auto:\\d+\$/.test(want)) {
      var slot = Math.max(1, parseInt(want.split(':')[1], 10) || 1) - 1;
      var activeOnly = list.filter(function (h) { return h.status === 'active'; });
      return activeOnly[slot] || list[slot] || activeOnly[0] || list[0] || null;
    }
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

  function playChime() {
    var t = resolvedTheme();
    if (!t.enableSoundAlerts) return;
    try {
      var Ctx = window.AudioContext || window.webkitAudioContext;
      if (!Ctx) return;
      var ctx = new Ctx();
      [587.33, 880, 1174.66].forEach(function (freq, idx) {
        var osc = ctx.createOscillator();
        var gain = ctx.createGain();
        osc.type = 'triangle';
        osc.frequency.value = freq;
        gain.gain.setValueAtTime(0.001, ctx.currentTime + idx * 0.11);
        gain.gain.exponentialRampToValueAtTime(0.14, ctx.currentTime + idx * 0.11 + 0.03);
        gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + idx * 0.11 + 0.42);
        osc.connect(gain); gain.connect(ctx.destination);
        osc.start(ctx.currentTime + idx * 0.11);
        osc.stop(ctx.currentTime + idx * 0.11 + 0.45);
      });
    } catch (_) {}
  }

  function spawnConfetti() {
    if (profile.alerts && profile.alerts.enableConfetti === false) return;
    var layer = document.getElementById('confettiLayer');
    if (!layer) return;
    var colors = ['#fbbf24', '#ec4899', '#22d3ee', '#a855f7', '#34d399', '#f8fafc'];
    for (var i = 0; i < 42; i++) {
      var p = document.createElement('div');
      p.className = 'ov-confetti';
      p.style.left = (Math.random() * 100) + '%';
      p.style.background = colors[i % colors.length];
      p.style.animationDelay = (Math.random() * 0.45) + 's';
      layer.appendChild(p);
      (function (el) { setTimeout(function () { if (el.parentNode) el.parentNode.removeChild(el); }, 3100); })(p);
    }
  }

  function showAlert(msg, isCaught) {
    var el = document.getElementById('alertBanner');
    if (!el) return;
    el.textContent = msg;
    el.classList.toggle('caught', !!isCaught);
    el.classList.add('show');
    if (isCaught) spawnConfetti();
    playChime();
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

  function attachSpriteFallback(img, src, fallbackChain) {
    var chain = Array.isArray(fallbackChain) ? fallbackChain.slice() : [];
    var idx = 0;
    img.dataset.primarySrc = src;
    img.onerror = function () {
      while (idx < chain.length && chain[idx] === img.src) idx++;
      if (idx < chain.length) {
        img.src = chain[idx++];
      }
    };
    if (img.src !== src) img.src = src;
  }

  function createWidgetShell(w) {
    var el = document.createElement('div');
    var isCutout = w.type === 'gameCutout' || w.type === 'camCutout';
    el.className = 'ov-widget ' + (isCutout ? 'ov-cutout' : 'ov-card') + (w.type === 'sprite' ? ' ov-sprite-wrap' : '');
    el.style.left = (w.x || 0) + 'px';
    el.style.top = (w.y || 0) + 'px';
    el.style.width = (w.width || 200) + 'px';
    el.style.height = (w.height || 100) + 'px';
    el.style.zIndex = String(w.zIndex || 1);
    el.dataset.widgetId = w.id;
    return el;
  }

  function patchWidget(el, w, bumpedHuntIds) {
    var opts = w.options || {};
    var t = resolvedTheme();
    var hunt = pickHunt(w.huntBinding);
    var dex = pickDex(w.dexBinding);
    var isCutout = w.type === 'gameCutout' || w.type === 'camCutout';
    if (isCutout) return;

    if (w.type === 'sprite') {
      var style = opts.spriteStyle || t.spriteStyle || 'home';
      var src = hunt && hunt.sprites ? (hunt.sprites[style] || hunt.spriteUrl || '') : '';
      var img = el.querySelector('img.ov-sprite-img');
      if (src) {
        if (!img) {
          img = document.createElement('img');
          el.insertBefore(img, el.firstChild);
        }
        img.className = 'ov-sprite-img' + (t.enableAnimations !== false ? ' anim' : '');
        img.alt = (hunt && hunt.pokemonName) || 'Target';
        if (img.dataset.primarySrc !== src) {
          attachSpriteFallback(img, src, hunt && hunt.sprites && hunt.sprites.fallbackChain);
        }
      } else if (img) {
        img.remove();
      }
      var pill = el.querySelector('.ov-pill') || el.appendChild(mk('div', 'ov-pill'));
      pill.textContent = '✨ ' + ((hunt && (hunt.pokemonName || hunt.title)) || (w.label || 'No active hunt'));
    } else if (w.type === 'counter') {
      var lbl = el.querySelector('.ov-label') || el.appendChild(mk('div', 'ov-label'));
      lbl.textContent = w.label || 'Encounters';
      var numEl = el.querySelector('.ov-value') || el.appendChild(mk('div', 'ov-value'));
      var h = w.height || 100;
      numEl.style.fontSize = Math.min(58, Math.max(20, Math.round(h * (opts.showTotalEncounters !== false ? 0.36 : 0.52)))) + 'px';
      var enc = hunt ? (hunt.currentEncounters || 0) : 0;
      numEl.textContent = enc.toLocaleString();
      var oddsVal = hunt ? (hunt.effectiveTargetOdds || hunt.baseOdds || 0) : 0;
      numEl.classList.toggle('over-odds', oddsVal > 0 && enc >= oddsVal && enc < oddsVal * 2);
      numEl.classList.toggle('double-over', oddsVal > 0 && enc >= oddsVal * 2);
      if (hunt && bumpedHuntIds[hunt.id]) {
        numEl.classList.remove('bump');
        void numEl.offsetWidth;
        numEl.classList.add('bump');
        clearTimeout(numEl._bumpTimer);
        numEl._bumpTimer = setTimeout(function () { numEl.classList.remove('bump'); }, 240);
      }
      var subEl = el.querySelector('.ov-sub');
      if (hunt && (opts.showTotalEncounters !== false || opts.showEncountersPerHour || opts.showSessionDelta)) {
        if (!subEl) subEl = el.appendChild(mk('div', 'ov-sub'));
        subEl.style.fontSize = Math.min(18, Math.max(11, Math.round(h * 0.14))) + 'px';
        var parts = [];
        if (opts.showTotalEncounters !== false) {
          parts.push('Total: ' + (hunt.totalEncounters || 0).toLocaleString());
        }
        var secs = liveSeconds(hunt);
        if (opts.showEncountersPerHour && secs >= 60) {
          var totalForRate = hunt.totalEncounters || hunt.currentEncounters || 0;
          parts.push(Math.round((totalForRate / secs) * 3600) + '/h');
        }
        if (opts.showSessionDelta && typeof sessionBaselineByHunt[hunt.id] === 'number') {
          var delta = (hunt.totalEncounters || 0) - sessionBaselineByHunt[hunt.id];
          if (delta > 0) parts.push('Session +' + delta.toLocaleString());
        }
        subEl.textContent = parts.join(' • ');
      } else if (subEl) {
        subEl.remove();
      }
    } else if (w.type === 'odds') {
      var oLbl = el.querySelector('.ov-label') || el.appendChild(mk('div', 'ov-label'));
      oLbl.textContent = w.label || 'Odds';
      var oVal = el.querySelector('.ov-value') || el.appendChild(mk('div', 'ov-value'));
      var oOdds = hunt ? Math.round(hunt.effectiveTargetOdds || hunt.baseOdds || 4096) : 4096;
      var prob = hunt ? calcOddsProb(hunt.currentEncounters || 0, oOdds, hunt.spawnsPerEncounter || 1) : '0.0';
      oVal.textContent = '1/' + oOdds.toLocaleString() + (opts.showBinomialOdds !== false ? ' • P(≥1) ' + prob + '%' : '');
      oVal.style.fontSize = Math.min(34, Math.max(16, Math.round((w.height || 100) * 0.30))) + 'px';
    } else if (w.type === 'timer') {
      var tLbl = el.querySelector('.ov-label') || el.appendChild(mk('div', 'ov-label'));
      tLbl.textContent = w.label || 'Timer';
      var tEl = el.querySelector('.ov-value') || el.appendChild(mk('div', 'ov-value'));
      tEl.dataset.timer = w.huntBinding || 'auto';
      tEl.textContent = formatTime(liveSeconds(hunt));
      tEl.style.fontSize = Math.min(44, Math.max(18, Math.round((w.height || 100) * 0.36))) + 'px';
    } else if (w.type === 'phases') {
      var pLbl = el.querySelector('.ov-label') || el.appendChild(mk('div', 'ov-label'));
      pLbl.textContent = w.label || 'Phase';
      var pVal = el.querySelector('.ov-value') || el.appendChild(mk('div', 'ov-value'));
      var phaseNum = hunt ? (hunt.phase || 1) : 1;
      var phaseCount = hunt && hunt.phaseHistory ? hunt.phaseHistory.length : 0;
      pVal.textContent = 'Phase #' + phaseNum;
      pVal.style.fontSize = Math.min(38, Math.max(18, Math.round((w.height || 100) * 0.32))) + 'px';
      var pSub = el.querySelector('.ov-sub');
      if (phaseCount > 0) {
        if (!pSub) pSub = el.appendChild(mk('div', 'ov-sub'));
        var latest = hunt.phaseHistory[phaseCount - 1];
        pSub.textContent = phaseCount + ' found • Last: ' + (latest.caughtPokemonName || 'Shiny');
      } else if (pSub) {
        pSub.remove();
      }
    } else if (w.type === 'dex' || w.type === 'goal') {
      var row = el.querySelector('.ov-row') || el.appendChild(mk('div', 'ov-row'));
      row.style.display = 'flex';
      row.style.justifyContent = 'space-between';
      row.style.alignItems = 'center';
      var left = row.querySelector('.ov-left') || row.appendChild(mk('div', 'ov-label ov-left'));
      var right = row.querySelector('.ov-right') || row.appendChild(mk('div', 'ov-label ov-right'));
      var currentVal = 0;
      var targetVal = 0;
      var titleText = '';
      if (w.type === 'goal') {
        targetVal = Math.max(1, parseInt(opts.goalTarget, 10) || (hunt ? Math.round(hunt.effectiveTargetOdds || hunt.baseOdds || 4096) : 4096));
        currentVal = hunt ? (hunt.currentEncounters || 0) : (dex ? (dex.displayCaught || 0) : 0);
        titleText = (w.label || 'Goal') + ' — ' + currentVal.toLocaleString() + ' / ' + targetVal.toLocaleString();
      } else {
        currentVal = dex ? (dex.displayCaught || 0) : 0;
        targetVal = dex ? (dex.totalCount || 0) : 0;
        titleText = dex ? (dex.title + ' — ' + currentVal + ' / ' + targetVal) : (w.label || 'Living Dex');
      }
      var pct = targetVal > 0 ? Math.min(100, Math.max(0, (currentVal / targetVal) * 100)) : 0;
      left.textContent = titleText;
      right.textContent = pct.toFixed(1) + '%';
      var track = el.querySelector('.ov-progress-track') || el.appendChild(mk('div', 'ov-progress-track'));
      var fill = track.querySelector('.ov-progress-fill') || track.appendChild(mk('div', 'ov-progress-fill'));
      fill.style.width = pct + '%';
    } else if (w.type === 'liveEncounter') {
      var lLbl = el.querySelector('.ov-label') || el.appendChild(mk('div', 'ov-label'));
      lLbl.textContent = w.label || 'Live Focus';
      var listEl = el.querySelector('.ov-live-list') || el.appendChild(mk('div', 'ov-live-list'));
      var focus = snapshot.trackerFocus || [];
      listEl.innerHTML = '';
      if (focus.length === 0) {
        listEl.appendChild(mk('div', 'ov-sub', 'Waiting for emulator encounter...'));
      } else {
        focus.forEach(function (enemy) {
          var chip = mk('div', 'ov-live-chip' + (enemy.shiny ? ' shiny' : '') + (enemy.inactive ? ' inactive' : ''));
          if (enemy.spriteUrl) {
            var ei = document.createElement('img');
            ei.src = enemy.spriteUrl;
            ei.alt = enemy.pokemonName || '';
            chip.appendChild(ei);
          }
          chip.appendChild(mk('span', '', (enemy.shiny ? '✨ ' : '') + (enemy.pokemonName || ('#' + enemy.pokemonId))));
          listEl.appendChild(chip);
        });
      }
    } else if (w.type === 'image') {
      var imgUrl = opts.imageUrl || '';
      var logo = el.querySelector('img.ov-custom-img');
      var fallbackLbl = el.querySelector('.ov-label');
      if (imgUrl && /^(https?:\\/\\/|\\/overlay\\/sprite\\/)/.test(imgUrl)) {
        if (fallbackLbl) fallbackLbl.remove();
        if (!logo) {
          logo = document.createElement('img');
          logo.className = 'ov-custom-img';
          logo.style.width = '100%';
          logo.style.height = '100%';
          logo.style.objectFit = 'contain';
          el.appendChild(logo);
        }
        if (logo.src !== imgUrl) logo.src = imgUrl;
        logo.alt = w.label || 'Image';
      } else {
        if (logo) logo.remove();
        var il = fallbackLbl || el.appendChild(mk('div', 'ov-label'));
        il.textContent = w.label || 'Logo';
      }
    } else {
      var txt = el.querySelector('.ov-text-body') || el.appendChild(mk('div', 'ov-text-body'));
      txt.textContent = w.label || '';
      txt.style.fontWeight = '800';
      txt.style.fontSize = (opts.fontSize || 30) + 'px';
      txt.style.textAlign = opts.textAlign || 'center';
    }
  }

  function render(bumpedHuntIds) {
    bumpedHuntIds = bumpedHuntIds || {};
    var canvas = document.getElementById('canvas');
    var autoHunt = pickHunt('auto');
    if (profile.theme && profile.theme.autoHideOnPause && autoHunt && autoHunt.status === 'paused') {
      canvas.classList.add('hidden-paused');
    } else {
      canvas.classList.remove('hidden-paused');
    }

    var visibleWidgets = (profile.widgets || []).filter(function (w) { return w.visible !== false; });
    var activeIds = {};
    visibleWidgets.forEach(function (w) {
      activeIds[w.id] = true;
      var el = widgetNodes[w.id];
      if (!el) {
        el = createWidgetShell(w);
        widgetNodes[w.id] = el;
        canvas.appendChild(el);
      }
      patchWidget(el, w, bumpedHuntIds);
    });
    Object.keys(widgetNodes).forEach(function (id) {
      if (!activeIds[id]) {
        if (widgetNodes[id].parentNode) widgetNodes[id].parentNode.removeChild(widgetNodes[id]);
        delete widgetNodes[id];
      }
    });
  }

  function showAuthExpired() {
    if (document.getElementById('ovAuthError')) return;
    var notice = mk('div', 'ov-auth-error', 'Overlay token expired — update OBS Browser-Source URL');
    notice.id = 'ovAuthError';
    document.body.appendChild(notice);
  }

  function loadSnapshot(triggerAlerts) {
    if (authRevoked) return Promise.resolve();
    return fetch('/overlay/api/snapshot?token=' + encodeURIComponent(overlayToken))
      .then(function (r) {
        if (r.status === 401 || r.status === 403) {
          authRevoked = true;
          if (ws) { try { ws.close(); } catch (_) {} }
          showAuthExpired();
          return null;
        }
        return r.ok ? r.json() : null;
      })
      .then(function (data) {
        if (!data) return;
        snapshot = data;
        var bumped = {};
        (snapshot.hunts || []).forEach(function (h) {
          if (typeof sessionBaselineByHunt[h.id] !== 'number') {
            sessionBaselineByHunt[h.id] = h.totalEncounters || 0;
          }
          var prevEnc = lastEncountersByHunt[h.id];
          var prevPhases = lastPhaseCountByHunt[h.id];
          var prevStatus = lastStatusByHunt[h.id];
          var pCount = (h.phaseHistory || []).length;
          if (triggerAlerts && profile.alerts) {
            if (profile.alerts.enableCounterBump && typeof prevEnc === 'number' && h.currentEncounters > prevEnc) {
              bumped[h.id] = true;
            }
            if (profile.alerts.enablePhaseAlert && typeof prevPhases === 'number' && pCount > prevPhases) {
              var latest = h.phaseHistory[pCount - 1];
              showAlert('✨ PHASE ' + (latest.phaseNumber || h.phase) + ' SHINY! — ' + (latest.caughtPokemonName || 'Shiny'), false);
            }
            if (profile.alerts.enableCaughtAlert && prevStatus && prevStatus !== 'completed' && h.status === 'completed') {
              showAlert('🎉 SHINY CAUGHT! — ' + (h.pokemonName || h.title) + ' (' + (h.currentEncounters || 0).toLocaleString() + ')', true);
            }
          }
          lastEncountersByHunt[h.id] = h.currentEncounters;
          lastPhaseCountByHunt[h.id] = pCount;
          lastStatusByHunt[h.id] = h.status;
        });
        render(bumped);
      })
      .catch(function () {});
  }

  function connectWs() {
    if (authRevoked) return;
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
      ws.onclose = function (ev) {
        if (ev && ev.code === 1008) {
          authRevoked = true;
          showAuthExpired();
          return;
        }
        if (authRevoked) return;
        setTimeout(connectWs, reconnectDelay);
        reconnectDelay = Math.min(15000, reconnectDelay * 1.5);
      };
      ws.onerror = function () { try { ws.close(); } catch (_) {} };
    } catch (_) {
      if (!authRevoked) setTimeout(connectWs, reconnectDelay);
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
  /// from the URL fragment (never sent to the server in HTTP logs), keeps them
  /// only in tab-scoped `sessionStorage` so F5 reloads continue working, and
  /// immediately strips them from the address bar via `history.replaceState`.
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
  .top { display: flex; align-items: center; justify-content: space-between; padding: 10px 16px; background: #12151e; border-bottom: 1px solid var(--border); gap: 8px; flex-wrap: wrap; }
  .brand { font-weight: 800; font-size: 15px; display: flex; align-items: center; gap: 8px; }
  .badge { background: linear-gradient(135deg, var(--accent), var(--accent-2)); color: #0b0e14; font-size: 10px; padding: 2px 8px; border-radius: 999px; font-weight: 800; }
  .studio { flex: 1; display: grid; grid-template-columns: 250px 1fr 340px; min-height: 0; }
  .side, .insp { background: var(--panel); padding: 14px; overflow-y: auto; display: flex; flex-direction: column; gap: 10px; }
  .side { border-right: 1px solid var(--border); }
  .insp { border-left: 1px solid var(--border); }
  .label { font-size: 11px; text-transform: uppercase; letter-spacing: 0.8px; color: var(--muted); font-weight: 700; margin-bottom: 4px; }
  .btn { background: var(--panel-2); color: var(--text); border: 1px solid var(--border); padding: 6px 10px; border-radius: 8px; font-size: 12px; font-weight: 600; cursor: pointer; }
  .btn:hover:not(:disabled) { border-color: var(--accent); }
  .btn.primary { background: var(--accent); border-color: var(--accent); color: #fff; }
  .btn.warn { border-color: var(--gold); color: var(--gold); }
  .btn:disabled { opacity: 0.4; cursor: not-allowed; }
  .chip { display: flex; justify-content: space-between; align-items: center; background: var(--panel-2); border: 1px solid var(--border); padding: 6px 9px; border-radius: 8px; font-size: 12px; margin-bottom: 5px; }
  .profile-btn { width: 100%; text-align: left; background: var(--panel-2); border: 1px solid var(--border); color: var(--text); padding: 8px 10px; border-radius: 8px; cursor: pointer; margin-bottom: 6px; font-size: 12.5px; }
  .profile-btn.active { border-color: var(--accent); background: rgba(124,92,255,0.16); }
  .center { display: flex; flex-direction: column; min-width: 0; background: #0a0c11; }
  .bar { display: flex; flex-wrap: wrap; gap: 6px; padding: 8px 12px; background: #131620; border-bottom: 1px solid var(--border); align-items: center; justify-content: space-between; }
  .viewport { flex: 1; display: flex; align-items: center; justify-content: center; overflow: auto; padding: 20px; position: relative; }
  #canvas { position: relative; border: 1px dashed #3f4865; transform-origin: center center; overflow: hidden; user-select: none; box-shadow: 0 20px 50px rgba(0,0,0,0.65); }
  #canvas.sim-bg { background: linear-gradient(135deg, #0d2b2a, #102a43, #1a1b3a); }
  #canvas.checker { background-color: #161922; background-image: linear-gradient(45deg,#1d2230 25%,transparent 25%),linear-gradient(-45deg,#1d2230 25%,transparent 25%),linear-gradient(45deg,transparent 75%,#1d2230 75%),linear-gradient(-45deg,transparent 75%,#1d2230 75%); background-size: 24px 24px; background-position: 0 0,0 12px,12px -12px,-12px 0; }
  .w { position: absolute; cursor: grab; display: flex; flex-direction: column; justify-content: center; padding: 10px 14px; border-radius: 14px; background: rgba(16,20,32,0.82); border: 1px solid rgba(255,255,255,0.16); color: #f8fafc; overflow: hidden; }
  .w.cutout { background: rgba(0,0,0,0.12); border: 4px solid var(--accent); align-items: center; text-align: center; }
  .w.sel { outline: 3px solid var(--accent-2); outline-offset: 2px; z-index: 999 !important; }
  .w img.prev-sprite { max-height: 68%; max-width: 90%; object-fit: contain; align-self: center; pointer-events: none; }
  .handle { position: absolute; right: 0; bottom: 0; width: 18px; height: 18px; background: var(--accent-2); border-radius: 4px 0 0 0; cursor: nwse-resize; }
  .grid2 { display: grid; grid-template-columns: 1fr 1fr; gap: 7px; }
  .grid3 { display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 6px; }
  .field { display: flex; flex-direction: column; gap: 3px; }
  .field label { font-size: 11px; color: var(--muted); }
  .field input, .field select, .field textarea { background: #10131b; border: 1px solid var(--border); color: var(--text); padding: 6px 8px; border-radius: 7px; font-size: 12px; width: 100%; }
  .field input[type="checkbox"] { width: auto; }
  .chk { display: flex; align-items: center; gap: 7px; font-size: 12px; color: var(--text); cursor: pointer; }
  .field textarea { font-family: ui-monospace, Consolas, monospace; min-height: 86px; }
  .url { background: #0d1017; border: 1px solid var(--border); padding: 8px; border-radius: 8px; font-family: ui-monospace, Consolas, monospace; font-size: 11px; color: #93c5fd; word-break: break-all; }
  .section { border-top: 1px solid var(--border); padding-top: 9px; display: flex; flex-direction: column; gap: 7px; }
  .preview-alert { position: fixed; top: 64px; left: 50%; transform: translateX(-50%); background: linear-gradient(135deg, #f59e0b, #ec4899); color: #fff; font-weight: 800; padding: 10px 22px; border-radius: 999px; box-shadow: 0 10px 28px rgba(0,0,0,0.45); display: none; z-index: 9999; }
  .preview-alert.caught { background: linear-gradient(135deg, #10b981, #fbbf24, #ec4899); }
  .toast { position: fixed; bottom: 16px; right: 16px; background: var(--green); color: #052e16; font-weight: 700; padding: 10px 14px; border-radius: 9px; opacity: 0; transition: 0.2s; pointer-events: none; z-index: 10000; }
  .toast.err { background: var(--danger); color: #450a0a; }
  .toast.show { opacity: 1; }
</style>
</head>
<body>
<div class="top">
  <div class="brand">PKScope <span class="badge">OVERLAY STUDIO</span></div>
  <div style="display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
    <button class="btn" id="btnUndo" disabled>Undo</button>
    <button class="btn" id="btnRedo" disabled>Redo</button>
    <button class="btn" id="btnBg">Game Preview: ON</button>
    <button class="btn warn" id="btnTestPhase">Test Phase Alert</button>
    <button class="btn warn" id="btnTestCaught">Test Caught Alert</button>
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
    <div class="section">
      <div class="label">Add Modules</div>
      <div id="modulePalette"></div>
    </div>
  </div>
  <div class="center">
    <div class="bar">
      <span id="meta" style="font-size:12px;color:var(--muted);">Loading profiles...</span>
      <span style="font-size:11px;color:var(--muted);">Drag • Resize • Arrows nudge • Del remove • Ctrl+Z/Y/S</span>
    </div>
    <div class="viewport" id="viewport"><div id="canvas" class="sim-bg"></div></div>
  </div>
  <div class="insp">
    <div class="field"><label>Profile Name</label><input id="profName" type="text" /></div>
    <div class="grid2">
      <div class="field"><label>Width</label><input id="profW" type="number" min="100" max="3840" /></div>
      <div class="field"><label>Height</label><input id="profH" type="number" min="100" max="3840" /></div>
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
    <div class="grid3">
      <div class="field"><label>Accent</label><input id="colAccent" type="color" value="#7c5cff" /></div>
      <div class="field"><label>Text</label><input id="colText" type="color" value="#f8fafc" /></div>
      <div class="field"><label>Card BG</label><input id="colCardBg" type="color" value="#101420" /></div>
    </div>
    <div class="grid2">
      <div class="field"><label>Opacity</label><input id="rngOpacity" type="range" min="0" max="1" step="0.02" value="0.82" /></div>
      <div class="field"><label>Radius</label><input id="rngRadius" type="range" min="0" max="48" value="14" /></div>
    </div>
    <div class="grid2">
      <div class="field"><label>Blur (px)</label><input id="rngBlur" type="range" min="0" max="40" value="10" /></div>
      <div class="field"><label>Sprite Style</label>
        <select id="selSprite"><option value="home">HOME</option><option value="artwork">Official Artwork</option><option value="pixel">Pixel</option></select>
      </div>
    </div>
    <div class="field"><label>Cutout Matte Backdrop (CSS color / gradient / transparent)</label><input id="inpBackdrop" type="text" placeholder="transparent" /></div>
    <div class="grid2">
      <div class="field"><label>Over-Odds Color</label><input id="colOverOdds" type="color" value="#f59e0b" /></div>
      <div style="display:flex;flex-direction:column;justify-content:center;gap:4px;padding-top:12px;">
        <label class="chk"><input id="chkSound" type="checkbox" /> Sound Chime</label>
        <label class="chk"><input id="chkAutoHide" type="checkbox" /> Hide on Pause</label>
      </div>
    </div>
    <div class="grid2">
      <label class="chk"><input id="chkPhaseAlert" type="checkbox" checked /> Phase Alert</label>
      <label class="chk"><input id="chkCaughtAlert" type="checkbox" checked /> Caught Alert</label>
      <label class="chk"><input id="chkConfetti" type="checkbox" checked /> Confetti</label>
      <label class="chk"><input id="chkBump" type="checkbox" checked /> Counter Bump</label>
    </div>

    <div id="selBox" class="section" style="display:none;">
      <div class="label">Selected Widget</div>
      <div class="field"><label>Label</label><input id="selLabel" type="text" /></div>
      <div class="grid2">
        <div class="field"><label>X</label><input id="selX" type="number" min="0" max="3840" /></div>
        <div class="field"><label>Y</label><input id="selY" type="number" min="0" max="3840" /></div>
      </div>
      <div class="grid3">
        <div class="field"><label>W</label><input id="selW" type="number" min="40" max="3840" /></div>
        <div class="field"><label>H</label><input id="selH" type="number" min="30" max="3840" /></div>
        <div class="field"><label>Z</label><input id="selZ" type="number" min="0" max="999" /></div>
      </div>
      <div id="aspectRow" style="display:none;gap:5px;">
        <button class="btn" data-ar="4:3" style="flex:1;">Lock 4:3</button>
        <button class="btn" data-ar="3:2" style="flex:1;">Lock 3:2</button>
        <button class="btn" data-ar="16:9" style="flex:1;">Lock 16:9</button>
      </div>
      <div class="grid2">
        <div class="field"><label>Hunt Binding</label><select id="selHuntBind"></select></div>
        <div class="field"><label>Dex Binding</label><select id="selDexBind"></select></div>
      </div>
      <div id="widgetOpts" style="display:flex;flex-direction:column;gap:6px;"></div>
      <div style="display:flex;gap:8px;margin-top:4px;">
        <button class="btn" id="btnDup" style="flex:1;">Duplicate</button>
        <button class="btn" id="btnDel" style="flex:1;color:var(--danger);border-color:var(--danger);">Delete</button>
      </div>
    </div>

    <div class="section">
      <div class="field"><label>Custom CSS</label><textarea id="customCss"></textarea></div>
      <div class="field"><label>Read-Only OBS URL</label><div class="url" id="obsUrl">-</div></div>
      <div class="grid3">
        <button class="btn" id="btnExport">Export JSON</button>
        <button class="btn" id="btnImport">Import JSON</button>
        <button class="btn" id="btnDeleteProf" style="color:var(--danger);border-color:var(--danger);">Delete</button>
      </div>
      <input id="importFile" type="file" accept=".json,application/json" style="display:none;" />
    </div>
  </div>
</div>
<div id="previewAlert" class="preview-alert"></div>
<div id="toast" class="toast"></div>
<script>
(function () {
  var hash = new URLSearchParams((window.location.hash || '').replace(/^#/, ''));
  var apiToken = hash.get('editorToken') || sessionStorage.getItem('pkscope_ov_api') || '';
  var overlayToken = hash.get('overlayToken') || sessionStorage.getItem('pkscope_ov_token') || '';
  if (hash.get('editorToken')) sessionStorage.setItem('pkscope_ov_api', apiToken);
  if (hash.get('overlayToken')) sessionStorage.setItem('pkscope_ov_token', overlayToken);
  if (window.location.hash) {
    try { window.history.replaceState(null, '', window.location.pathname); } catch (_) {}
  }

  var PRESETS = {
    darkGlass: { accentColor: '#7c5cff', textColor: '#f8fafc', cardBgColor: '#101420', cardOpacity: 0.82, blurPx: 10, borderRadius: 14, borderColor: 'rgba(255,255,255,0.14)' },
    neonCyber: { accentColor: '#22d3ee', textColor: '#ecfeff', cardBgColor: '#090c1a', cardOpacity: 0.86, blurPx: 12, borderRadius: 10, borderColor: 'rgba(34,211,238,0.55)' },
    retroGb: { accentColor: '#8bac0f', textColor: '#9bbc0f', cardBgColor: '#0f380f', cardOpacity: 0.94, blurPx: 0, borderRadius: 4, borderColor: 'rgba(139,172,15,0.8)' },
    lightFrost: { accentColor: '#4f46e5', textColor: '#0f172a', cardBgColor: '#f8fafc', cardOpacity: 0.88, blurPx: 14, borderRadius: 16, borderColor: 'rgba(15,23,42,0.16)' },
    ultraMinimal: { accentColor: '#ffffff', textColor: '#ffffff', cardBgColor: '#000000', cardOpacity: 0.28, blurPx: 0, borderRadius: 8, borderColor: 'rgba(255,255,255,0.0)' }
  };

  var profiles = [];
  var active = null;
  var selectedId = null;
  var undoStack = [];
  var redoStack = [];
  var simBg = true;
  var idSeq = 0;
  var snapshot = { hunts: [], dexes: [], trackerFocus: [] };

  var MODULES = [
    ['sprite', 'Target Sprite'], ['counter', 'Encounter Counter'], ['odds', 'Odds & P(>=1)'],
    ['timer', 'Live Timer'], ['phases', 'Phase History'], ['dex', 'Dex Progress'],
    ['liveEncounter', 'Live Encounter'], ['goal', 'Goal / Milestone'],
    ['gameCutout', 'Game Cutout'], ['camCutout', 'Facecam Cutout'], ['text', 'Custom Text'], ['image', 'Custom Logo']
  ];

  function nextId() { return 'w_' + Date.now() + '_' + (++idSeq); }

  function toast(msg, isErr) {
    var t = document.getElementById('toast');
    t.textContent = msg;
    t.classList.toggle('err', !!isErr);
    t.classList.add('show');
    clearTimeout(window._tt);
    window._tt = setTimeout(function () { t.classList.remove('show'); }, 2600);
  }

  function showPreviewAlert(msg, isCaught) {
    var a = document.getElementById('previewAlert');
    a.textContent = msg;
    a.classList.toggle('caught', !!isCaught);
    a.style.display = 'block';
    clearTimeout(window._pa);
    window._pa = setTimeout(function () { a.style.display = 'none'; }, 2600);
  }

  function pushUndo() {
    if (!active) return;
    undoStack.push(JSON.stringify(active));
    if (undoStack.length > 40) undoStack.shift();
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

  function ensureTheme() {
    if (!active.theme) active.theme = Object.assign({}, PRESETS.darkGlass);
    if (!active.alerts) active.alerts = { enableCounterBump: true, enablePhaseAlert: true, enableCaughtAlert: true, enableConfetti: true, alertDurationMs: 3200 };
  }

  function updateObsUrl() {
    if (!active) return;
    var url = window.location.origin + '/overlay/' + active.id + (overlayToken ? ('?token=' + encodeURIComponent(overlayToken)) : '');
    document.getElementById('obsUrl').textContent = url;
  }

  function populateBindings(w) {
    var hs = document.getElementById('selHuntBind');
    hs.innerHTML = '';
    [['auto', 'Auto #1 (Active)'], ['auto:2', 'Auto #2'], ['auto:3', 'Auto #3'], ['auto:4', 'Auto #4']].forEach(function (pair) {
      var o = document.createElement('option'); o.value = pair[0]; o.textContent = pair[1]; hs.appendChild(o);
    });
    (snapshot.hunts || []).forEach(function (h) {
      var o = document.createElement('option'); o.value = h.id; o.textContent = h.pokemonName || h.title || h.id; hs.appendChild(o);
    });
    hs.value = w.huntBinding || 'auto';

    var ds = document.getElementById('selDexBind');
    ds.innerHTML = '';
    var d0 = document.createElement('option'); d0.value = 'auto'; d0.textContent = 'Auto (First Dex)'; ds.appendChild(d0);
    (snapshot.dexes || []).forEach(function (d) {
      var o = document.createElement('option'); o.value = d.id; o.textContent = d.title || d.id; ds.appendChild(o);
    });
    ds.value = w.dexBinding || 'auto';
  }

  function renderWidgetOptions(w) {
    var host = document.getElementById('widgetOpts');
    host.innerHTML = '';
    if (!w.options) w.options = {};
    function addChk(key, label, def) {
      var lbl = document.createElement('label'); lbl.className = 'chk';
      var cb = document.createElement('input'); cb.type = 'checkbox';
      cb.checked = w.options[key] !== undefined ? !!w.options[key] : def;
      cb.onchange = function () { pushUndo(); w.options[key] = cb.checked; renderCanvas(); };
      lbl.appendChild(cb); lbl.appendChild(document.createTextNode(' ' + label));
      host.appendChild(lbl);
    }
    function addInput(key, label, type, def) {
      var f = document.createElement('div'); f.className = 'field';
      var l = document.createElement('label'); l.textContent = label;
      var i = document.createElement('input'); i.type = type; i.value = w.options[key] !== undefined ? w.options[key] : def;
      i.oninput = function () { w.options[key] = type === 'number' ? (parseInt(i.value, 10) || def) : i.value; renderCanvas(); };
      f.appendChild(l); f.appendChild(i); host.appendChild(f);
    }
    if (w.type === 'counter') {
      addChk('showTotalEncounters', 'Show Total', true);
      addChk('showEncountersPerHour', 'Show Enc./h', true);
      addChk('showSessionDelta', 'Show Session +N', true);
    } else if (w.type === 'odds') {
      addChk('showBinomialOdds', 'Show P(≥1)', true);
    } else if (w.type === 'image') {
      addInput('imageUrl', 'Image URL (https:// or /overlay/sprite/...)', 'text', '');
    } else if (w.type === 'goal') {
      addInput('goalTarget', 'Goal Target Count', 'number', 4096);
    } else if (w.type === 'text') {
      addInput('fontSize', 'Font Size (px)', 'number', 30);
      var f = document.createElement('div'); f.className = 'field';
      var l = document.createElement('label'); l.textContent = 'Text Align';
      var s = document.createElement('select');
      ['left', 'center', 'right'].forEach(function (al) { var o = document.createElement('option'); o.value = al; o.textContent = al; s.appendChild(o); });
      s.value = w.options.textAlign || 'center';
      s.onchange = function () { w.options.textAlign = s.value; renderCanvas(); };
      f.appendChild(l); f.appendChild(s); host.appendChild(f);
    }
  }

  function renderPalette() {
    var root = document.getElementById('modulePalette');
    root.innerHTML = '';
    MODULES.forEach(function (pair) {
      var chip = document.createElement('div'); chip.className = 'chip';
      var span = document.createElement('span'); span.textContent = pair[1];
      var b = document.createElement('button'); b.className = 'btn'; b.textContent = '+ Add';
      b.onclick = function () {
        if (!active) return;
        pushUndo();
        var isCut = pair[0] === 'gameCutout' || pair[0] === 'camCutout';
        var w = { id: nextId(), type: pair[0], label: pair[1], x: 40, y: 40, width: isCut ? 640 : 320, height: isCut ? 480 : 120, zIndex: (active.widgets || []).length + 1, visible: true, huntBinding: 'auto', dexBinding: 'auto', options: {} };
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
      b.onclick = function () { active = JSON.parse(JSON.stringify(p)); ensureTheme(); selectedId = null; undoStack = []; redoStack = []; syncUndoBtns(); renderProfileList(); syncInspector(); renderCanvas(); };
      root.appendChild(b);
    });
  }

  function syncInspector() {
    if (!active) return;
    ensureTheme();
    document.getElementById('profName').value = active.name || '';
    document.getElementById('profW').value = active.canvasWidth || 1920;
    document.getElementById('profH').value = active.canvasHeight || 1080;
    document.getElementById('themePreset').value = active.theme.preset || 'darkGlass';
    document.getElementById('colAccent').value = /^#[0-9a-fA-F]{6}$/.test(active.theme.accentColor || '') ? active.theme.accentColor : '#7c5cff';
    document.getElementById('colText').value = /^#[0-9a-fA-F]{6}$/.test(active.theme.textColor || '') ? active.theme.textColor : '#f8fafc';
    document.getElementById('colCardBg').value = /^#[0-9a-fA-F]{6}$/.test(active.theme.cardBgColor || '') ? active.theme.cardBgColor : '#101420';
    document.getElementById('rngOpacity').value = active.theme.cardOpacity !== undefined ? active.theme.cardOpacity : 0.82;
    document.getElementById('rngRadius').value = active.theme.borderRadius !== undefined ? active.theme.borderRadius : 14;
    document.getElementById('rngBlur').value = active.theme.blurPx !== undefined ? active.theme.blurPx : 10;
    document.getElementById('selSprite').value = active.theme.spriteStyle || 'home';
    document.getElementById('inpBackdrop').value = active.theme.canvasBackdrop || 'transparent';
    document.getElementById('colOverOdds').value = /^#[0-9a-fA-F]{6}$/.test(active.theme.overOddsColor || '') ? active.theme.overOddsColor : '#f59e0b';
    document.getElementById('chkSound').checked = !!active.theme.enableSoundAlerts;
    document.getElementById('chkAutoHide').checked = !!active.theme.autoHideOnPause;
    document.getElementById('chkPhaseAlert').checked = active.alerts.enablePhaseAlert !== false;
    document.getElementById('chkCaughtAlert').checked = active.alerts.enableCaughtAlert !== false;
    document.getElementById('chkConfetti').checked = active.alerts.enableConfetti !== false;
    document.getElementById('chkBump').checked = active.alerts.enableCounterBump !== false;
    document.getElementById('customCss').value = active.customCss || '';
    document.getElementById('meta').textContent = active.name + ' • ' + active.canvasWidth + '×' + active.canvasHeight;
    var w = (active.widgets || []).find(function (x) { return x.id === selectedId; });
    document.getElementById('selBox').style.display = w ? 'flex' : 'none';
    if (w) {
      document.getElementById('selLabel').value = w.label || '';
      document.getElementById('selX').value = Math.round(w.x || 0);
      document.getElementById('selY').value = Math.round(w.y || 0);
      document.getElementById('selW').value = Math.round(w.width || 100);
      document.getElementById('selH').value = Math.round(w.height || 100);
      document.getElementById('selZ').value = w.zIndex || 1;
      var isCut = w.type === 'gameCutout' || w.type === 'camCutout';
      document.getElementById('aspectRow').style.display = isCut ? 'flex' : 'none';
      populateBindings(w);
      renderWidgetOptions(w);
    }
    updateObsUrl();
  }

  function hexToRgba(hex, a) {
    if (!hex || hex.charAt(0) !== '#') return 'rgba(16,20,32,' + a + ')';
    var r = parseInt(hex.slice(1,3), 16) || 16;
    var g = parseInt(hex.slice(3,5), 16) || 20;
    var b = parseInt(hex.slice(5,7), 16) || 32;
    return 'rgba(' + r + ',' + g + ',' + b + ',' + a + ')';
  }

  function previewHunt(binding) {
    var list = snapshot.hunts || [];
    if (binding && /^auto:\d+$/.test(binding)) {
      var idx = Math.max(1, parseInt(binding.split(':')[1], 10) || 1) - 1;
      return list[idx] || list[0] || null;
    }
    if (binding && binding !== 'auto') {
      var match = list.find(function (h) { return h.id === binding; });
      if (match) return match;
    }
    return list[0] || null;
  }

  function renderCanvas() {
    var c = document.getElementById('canvas');
    if (!active) { c.innerHTML = ''; return; }
    ensureTheme();
    var cw = active.canvasWidth || 1920;
    var ch = active.canvasHeight || 1080;
    var vp = document.getElementById('viewport');
    var scale = Math.min(1, (vp.clientWidth - 40) / cw, (vp.clientHeight - 40) / ch);
    scale = Math.max(0.18, scale);
    c.style.width = cw + 'px';
    c.style.height = ch + 'px';
    c.style.transform = 'scale(' + scale + ')';
    c.className = simBg ? 'sim-bg' : 'checker';
    var bd = (active.theme.canvasBackdrop || 'transparent').trim();
    c.style.background = (bd && bd !== 'transparent') ? bd : '';
    c.innerHTML = '';

    (active.widgets || []).forEach(function (w) {
      var el = document.createElement('div');
      var isCut = w.type === 'gameCutout' || w.type === 'camCutout';
      el.className = 'w' + (isCut ? ' cutout' : '') + (selectedId === w.id ? ' sel' : '');
      el.style.left = w.x + 'px'; el.style.top = w.y + 'px';
      el.style.width = w.width + 'px'; el.style.height = w.height + 'px';
      el.style.zIndex = String(w.zIndex || 1);
      el.style.borderRadius = (active.theme.borderRadius !== undefined ? active.theme.borderRadius : 14) + 'px';
      el.style.color = active.theme.textColor || '#f8fafc';
      if (!isCut) {
        el.style.background = hexToRgba(active.theme.cardBgColor || '#101420', active.theme.cardOpacity !== undefined ? active.theme.cardOpacity : 0.82);
        el.style.borderColor = active.theme.borderColor || 'rgba(255,255,255,0.2)';
      } else {
        el.style.borderColor = active.theme.accentColor || '#7c5cff';
      }

      var h = previewHunt(w.huntBinding);
      if (w.type === 'sprite' && h && h.sprites && h.sprites[active.theme.spriteStyle || 'home']) {
        var img = document.createElement('img');
        img.className = 'prev-sprite';
        img.src = h.sprites[active.theme.spriteStyle || 'home'];
        el.appendChild(img);
      }
      var title = document.createElement('div');
      title.style.fontWeight = '800';
      title.style.fontSize = Math.min(28, Math.max(14, Math.round(w.height * 0.22))) + 'px';
      title.style.textAlign = 'center';
      if (w.type === 'counter' && h) title.textContent = (h.currentEncounters || 0).toLocaleString();
      else if (w.type === 'odds' && h) title.textContent = '1/' + Math.round(h.effectiveTargetOdds || h.baseOdds || 4096).toLocaleString();
      else title.textContent = w.label || w.type;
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
            w.width = Math.max(40, Math.min(cw - w.x, Math.round((ow + dx) / 10) * 10));
            w.height = Math.max(30, Math.min(ch - w.y, Math.round((oh + dy) / 10) * 10));
          } else {
            w.x = Math.max(0, Math.min(cw - w.width, Math.round((ox + dx) / 10) * 10));
            w.y = Math.max(0, Math.min(ch - w.height, Math.round((oy + dy) / 10) * 10));
          }
          renderCanvas();
          if (selectedId === w.id) {
            document.getElementById('selX').value = Math.round(w.x);
            document.getElementById('selY').value = Math.round(w.y);
            document.getElementById('selW').value = Math.round(w.width);
            document.getElementById('selH').value = Math.round(w.height);
          }
        }
        function mu() { window.removeEventListener('mousemove', mm); window.removeEventListener('mouseup', mu); }
        window.addEventListener('mousemove', mm); window.addEventListener('mouseup', mu);
      };
      c.appendChild(el);
    });
  }

  function loadSnapshotPreview() {
    if (!overlayToken) return;
    fetch('/overlay/api/snapshot?token=' + encodeURIComponent(overlayToken))
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (d) { if (d) { snapshot = d; renderCanvas(); if (selectedId) syncInspector(); } })
      .catch(function () {});
  }

  function loadProfiles() {
    if (!apiToken) {
      document.getElementById('meta').textContent = 'Open Studio from PKScope Settings to enable saving.';
      return;
    }
    fetch('/api/overlay/profiles', { headers: authHeaders() })
      .then(function (r) { if (!r.ok) throw new Error('HTTP ' + r.status); return r.json(); })
      .then(function (d) {
        profiles = d.profiles || [];
        if (profiles.length) {
          var keep = active && profiles.find(function (p) { return p.id === active.id; });
          active = JSON.parse(JSON.stringify(keep || profiles[0]));
          ensureTheme();
        }
        renderProfileList(); syncInspector(); renderCanvas(); loadSnapshotPreview();
      })
      .catch(function () { toast('Auth failed — reopen from PKScope Settings.', true); });
  }

  function bindLiveTheme(id, fn) {
    var el = document.getElementById(id);
    if (!el) return;
    el.addEventListener('input', function () { if (!active) return; ensureTheme(); fn(el); renderCanvas(); });
    el.addEventListener('change', function () { if (!active) return; ensureTheme(); fn(el); renderCanvas(); });
  }
  bindLiveTheme('profName', function (el) { active.name = el.value; document.getElementById('meta').textContent = active.name + ' • ' + active.canvasWidth + '×' + active.canvasHeight; });
  bindLiveTheme('profW', function (el) { active.canvasWidth = Math.max(100, Math.min(3840, parseInt(el.value, 10) || 1920)); });
  bindLiveTheme('profH', function (el) { active.canvasHeight = Math.max(100, Math.min(3840, parseInt(el.value, 10) || 1080)); });
  bindLiveTheme('colAccent', function (el) { active.theme.accentColor = el.value; });
  bindLiveTheme('colText', function (el) { active.theme.textColor = el.value; });
  bindLiveTheme('colCardBg', function (el) { active.theme.cardBgColor = el.value; });
  bindLiveTheme('rngOpacity', function (el) { active.theme.cardOpacity = parseFloat(el.value); });
  bindLiveTheme('rngRadius', function (el) { active.theme.borderRadius = parseFloat(el.value); });
  bindLiveTheme('rngBlur', function (el) { active.theme.blurPx = parseFloat(el.value); });
  bindLiveTheme('selSprite', function (el) { active.theme.spriteStyle = el.value; });
  bindLiveTheme('inpBackdrop', function (el) { active.theme.canvasBackdrop = el.value.trim() || 'transparent'; });
  bindLiveTheme('colOverOdds', function (el) { active.theme.overOddsColor = el.value; });
  bindLiveTheme('chkSound', function (el) { active.theme.enableSoundAlerts = el.checked; });
  bindLiveTheme('chkAutoHide', function (el) { active.theme.autoHideOnPause = el.checked; });
  bindLiveTheme('chkPhaseAlert', function (el) { active.alerts.enablePhaseAlert = el.checked; });
  bindLiveTheme('chkCaughtAlert', function (el) { active.alerts.enableCaughtAlert = el.checked; });
  bindLiveTheme('chkConfetti', function (el) { active.alerts.enableConfetti = el.checked; });
  bindLiveTheme('chkBump', function (el) { active.alerts.enableCounterBump = el.checked; });
  bindLiveTheme('customCss', function (el) { active.customCss = el.value; });

  document.getElementById('themePreset').onchange = function () {
    if (!active) return;
    pushUndo(); ensureTheme();
    var preset = PRESETS[this.value] || PRESETS.darkGlass;
    active.theme = Object.assign({}, active.theme, preset, { preset: this.value });
    syncInspector(); renderCanvas();
  };

  function bindSelNum(id, prop, min, max) {
    document.getElementById(id).oninput = function () {
      var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
      if (!w) return;
      var v = parseFloat(this.value);
      if (isNaN(v)) return;
      w[prop] = Math.max(min, Math.min(max, v));
      renderCanvas();
    };
  }
  bindSelNum('selX', 'x', 0, 3840);
  bindSelNum('selY', 'y', 0, 3840);
  bindSelNum('selW', 'width', 40, 3840);
  bindSelNum('selH', 'height', 30, 3840);
  bindSelNum('selZ', 'zIndex', 0, 999);
  document.getElementById('selHuntBind').onchange = function () {
    var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
    if (w) { w.huntBinding = this.value; renderCanvas(); }
  };
  document.getElementById('selDexBind').onchange = function () {
    var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
    if (w) { w.dexBinding = this.value; renderCanvas(); }
  };
  document.querySelectorAll('#aspectRow [data-ar]').forEach(function (btn) {
    btn.onclick = function () {
      var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
      if (!w) return;
      pushUndo();
      var parts = btn.dataset.ar.split(':');
      var ratio = parseFloat(parts[0]) / parseFloat(parts[1]);
      w.height = Math.max(30, Math.round(w.width / ratio));
      syncInspector(); renderCanvas();
    };
  });

  document.getElementById('viewport').onclick = function (e) {
    if (e.target === this || e.target === document.getElementById('canvas')) {
      selectedId = null; syncInspector(); renderCanvas();
    }
  };

  function saveActiveProfile() {
    if (!active || !apiToken) return toast('Open from PKScope to save.', true);
    ensureTheme();
    fetch('/api/overlay/profiles/' + encodeURIComponent(active.id), {
      method: 'PUT', headers: authHeaders(), body: JSON.stringify(active)
    }).then(function (r) {
      return r.json().then(function (data) {
        if (!r.ok) throw new Error((data && data.error) || ('HTTP ' + r.status));
        return data;
      });
    }).then(function (saved) {
      var idx = profiles.findIndex(function (p) { return p.id === saved.id; });
      if (idx >= 0) profiles[idx] = saved; else profiles.push(saved);
      active = JSON.parse(JSON.stringify(saved));
      renderProfileList(); syncInspector(); renderCanvas();
      toast('Saved & pushed live to OBS!');
    }).catch(function (err) { toast('Save failed: ' + err.message, true); });
  }
  document.getElementById('btnSave').onclick = saveActiveProfile;

  document.getElementById('btnNewProfile').onclick = function () {
    var slug = 'custom-' + Math.floor(Math.random() * 9000 + 1000);
    active = { id: slug, name: 'Custom Overlay', canvasWidth: 1920, canvasHeight: 1080, canvasMode: 'stream16x9', theme: Object.assign({}, PRESETS.darkGlass), widgets: [], customCss: '', alerts: { enableCounterBump: true, enablePhaseAlert: true, enableCaughtAlert: true, enableConfetti: true, alertDurationMs: 3200 } };
    profiles.push(active); renderProfileList(); syncInspector(); renderCanvas();
  };
  document.getElementById('btnDeleteProf').onclick = function () {
    if (!active || !apiToken) return;
    fetch('/api/overlay/profiles/' + encodeURIComponent(active.id), { method: 'DELETE', headers: authHeaders() })
      .then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status);
        active = null; loadProfiles(); toast('Profile deleted.');
      })
      .catch(function (err) { toast('Delete failed: ' + err.message, true); });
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
  document.getElementById('btnTestPhase').onclick = function () { showPreviewAlert('✨ PHASE 2 SHINY! — Zubat', false); };
  document.getElementById('btnTestCaught').onclick = function () { showPreviewAlert('🎉 SHINY CAUGHT! — Umbreon (1,428)', true); };
  document.getElementById('btnCopyUrl').onclick = function () {
    var u = document.getElementById('obsUrl').textContent;
    if (navigator.clipboard) navigator.clipboard.writeText(u).catch(function () {});
    toast('OBS URL copied!');
  };
  document.getElementById('btnExport').onclick = function () {
    if (!active) return;
    var txt = JSON.stringify(active, null, 2);
    if (navigator.clipboard) navigator.clipboard.writeText(txt).catch(function () {});
    try {
      var blob = new Blob([txt], { type: 'application/json' });
      var a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = active.id + '.overlay.json';
      a.click();
    } catch (_) {}
    toast('Profile JSON exported & copied!');
  };
  document.getElementById('btnImport').onclick = function () {
    document.getElementById('importFile').click();
  };
  document.getElementById('importFile').onchange = function () {
    var file = this.files && this.files[0];
    if (!file || !apiToken) return;
    var reader = new FileReader();
    reader.onload = function () {
      fetch('/api/overlay/profiles/import', {
        method: 'POST', headers: authHeaders(), body: JSON.stringify({ rawJson: String(reader.result || '') })
      }).then(function (r) {
        return r.json().then(function (data) {
          if (!r.ok) throw new Error((data && data.error) || ('HTTP ' + r.status));
          return data;
        });
      }).then(function () {
        loadProfiles();
        toast('Profiles imported & synced!');
      }).catch(function (err) { toast('Import failed: ' + err.message, true); });
    };
    reader.readAsText(file);
    this.value = '';
  };
  document.getElementById('selLabel').oninput = function () {
    var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
    if (w) { w.label = this.value; renderCanvas(); }
  };
  document.getElementById('btnDup').onclick = function () {
    var w = active && active.widgets.find(function (x) { return x.id === selectedId; });
    if (!w) return; pushUndo();
    var copy = JSON.parse(JSON.stringify(w));
    copy.id = nextId(); copy.x += 30; copy.y += 30;
    active.widgets.push(copy); selectedId = copy.id; renderCanvas(); syncInspector();
  };
  document.getElementById('btnDel').onclick = function () {
    if (!active || !selectedId) return; pushUndo();
    active.widgets = active.widgets.filter(function (x) { return x.id !== selectedId; });
    selectedId = null; renderCanvas(); syncInspector();
  };
  window.addEventListener('keydown', function (e) {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's') { e.preventDefault(); saveActiveProfile(); return; }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z' && !e.shiftKey) {
      if (undoStack.length) { e.preventDefault(); document.getElementById('btnUndo').click(); }
      return;
    }
    if ((e.ctrlKey || e.metaKey) && (e.key.toLowerCase() === 'y' || (e.shiftKey && e.key.toLowerCase() === 'z'))) {
      if (redoStack.length) { e.preventDefault(); document.getElementById('btnRedo').click(); }
      return;
    }
    if (!active || !selectedId || ['INPUT','TEXTAREA','SELECT'].includes(document.activeElement.tagName)) return;
    var w = active.widgets.find(function (x) { return x.id === selectedId; });
    if (!w) return;
    if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); document.getElementById('btnDel').click(); return; }
    var step = e.shiftKey ? 20 : 4;
    if (e.key === 'ArrowLeft') { pushUndo(); w.x = Math.max(0, w.x - step); }
    else if (e.key === 'ArrowRight') { pushUndo(); w.x = Math.min((active.canvasWidth || 1920) - w.width, w.x + step); }
    else if (e.key === 'ArrowUp') { pushUndo(); w.y = Math.max(0, w.y - step); }
    else if (e.key === 'ArrowDown') { pushUndo(); w.y = Math.min((active.canvasHeight || 1080) - w.height, w.y + step); }
    else return;
    e.preventDefault(); renderCanvas(); syncInspector();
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
