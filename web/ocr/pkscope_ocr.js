// Offline Smart-Hybrid Tesseract.js OCR wrapper for PKScope Web
// - Local bundled languages (`deu`, `eng`) are served from ./ocr/lang/ (100% offline, no external requests).
// - Additional supported languages (`fra`, `spa`, `ita`, `jpn`, `kor`, `chi_sim`, `chi_tra`, `nld`, `pol`, `por`, `rus`)
//   are lazily fetched once from https://tessdata.projectnaptha.com/4.0.0_fast and cached in IndexedDB (`keyval-store`).
//   This origin is explicitly allowlisted in web/index.html's Content-Security-Policy `connect-src`.
// - Security: ALLOWED_LANGS strictly validates `langCode` before any IndexedDB lookup or worker/URL fetch.
(function () {
  const LOCAL_LANGS = new Set(['deu', 'eng']);
  const ALLOWED_LANGS = new Set([
    'deu', 'eng', 'fra', 'spa', 'ita', 'jpn', 'kor',
    'chi_sim', 'chi_tra', 'nld', 'pol', 'por', 'rus',
  ]);
  const REMOTE_TESSDATA_URL = 'https://tessdata.projectnaptha.com/4.0.0_fast';

  function normalizeAndValidateLangCode(langCode) {
    const normalized = typeof langCode === 'string' ? langCode.trim() : '';
    if (!ALLOWED_LANGS.has(normalized)) {
      throw new Error(`Unsupported Web OCR language code: ${normalized || '(empty)'}`);
    }
    return normalized;
  }

  let activeWorker = null;
  let activeLang = null;
  let pendingChain = Promise.resolve();
  let reusableCanvas = null;
  const cachedExtraLangs = new Set();

  function getReusableCanvas(width, height) {
    if (!reusableCanvas) {
      reusableCanvas =
        typeof OffscreenCanvas !== 'undefined'
          ? new OffscreenCanvas(width, height)
          : document.createElement('canvas');
    }
    if (reusableCanvas.width !== width) reusableCanvas.width = width;
    if (reusableCanvas.height !== height) reusableCanvas.height = height;
    return reusableCanvas;
  }

  function getBaseHrefPath() {
    const baseEl = document.querySelector('base');
    const href = baseEl ? baseEl.getAttribute('href') : '/';
    if (!href || href === '/') return '/';
    return href.endsWith('/') ? href : href + '/';
  }

  async function isLangInIndexedDb(langCode) {
    if (!ALLOWED_LANGS.has(langCode)) return false;
    if (cachedExtraLangs.has(langCode)) return true;
    try {
      const dbReq = indexedDB.open('keyval-store');
      return await new Promise((resolve) => {
        dbReq.onerror = () => resolve(false);
        dbReq.onupgradeneeded = () => {
          dbReq.transaction?.abort();
          resolve(false);
        };
        dbReq.onsuccess = () => {
          try {
            const db = dbReq.result;
            if (!db.objectStoreNames.contains('keyval')) {
              db.close();
              resolve(false);
              return;
            }
            const tx = db.transaction('keyval', 'readonly');
            const store = tx.objectStore('keyval');
            const keysReq = store.getAllKeys();
            keysReq.onsuccess = () => {
              const keys = keysReq.result || [];
              const found = keys.some(
                (k) => typeof k === 'string' && k.includes(langCode + '.traineddata')
              );
              if (found) cachedExtraLangs.add(langCode);
              db.close();
              resolve(found);
            };
            keysReq.onerror = () => {
              db.close();
              resolve(false);
            };
          } catch (_) {
            resolve(false);
          }
        };
      });
    } catch (_) {
      return false;
    }
  }

  async function ensureWorker(langCode) {
    const validatedLang = normalizeAndValidateLangCode(langCode);
    if (!window.Tesseract || typeof window.Tesseract.createWorker !== 'function') {
      throw new Error('Tesseract.js ist noch nicht geladen.');
    }
    if (activeWorker && activeLang === validatedLang) {
      return { worker: activeWorker, cacheSource: LOCAL_LANGS.has(validatedLang) ? 'localBundled' : 'indexedDbCache' };
    }
    if (activeWorker) {
      try {
        await activeWorker.terminate();
      } catch (_) {}
      activeWorker = null;
      activeLang = null;
    }

    const base = getBaseHrefPath();
    const isLocal = LOCAL_LANGS.has(validatedLang);
    const alreadyCached = isLocal ? true : await isLangInIndexedDb(validatedLang);
    const langPath = isLocal ? `${base}ocr/lang` : REMOTE_TESSDATA_URL;

    activeWorker = await window.Tesseract.createWorker(validatedLang, 1, {
      workerPath: `${base}ocr/worker.min.js`,
      corePath: `${base}ocr/`,
      langPath,
      cacheMethod: 'write',
      logger: () => {},
    });
    activeLang = validatedLang;
    if (!isLocal) cachedExtraLangs.add(validatedLang);

    return {
      worker: activeWorker,
      cacheSource: isLocal
        ? 'localBundled'
        : alreadyCached
        ? 'indexedDbCache'
        : 'downloadedToIndexedDb',
    };
  }

  async function recognizeRgbaInternal(rgbaBytes, width, height, langCode) {
    if (!rgbaBytes || width <= 0 || height <= 0) {
      return { lines: [], cacheSource: 'localBundled', error: 'Empty frame' };
    }
    const expectedLen = width * height * 4;
    if (rgbaBytes.byteLength < expectedLen) {
      return { lines: [], cacheSource: 'localBundled', error: 'Buffer smaller than frame dimensions' };
    }
    const { worker, cacheSource } = await ensureWorker(langCode || 'eng');
    const canvas = getReusableCanvas(width, height);
    const ctx = canvas.getContext('2d');
    const clamped = new Uint8ClampedArray(rgbaBytes.buffer, rgbaBytes.byteOffset, expectedLen);
    const imgData = new ImageData(clamped, width, height);
    ctx.putImageData(imgData, 0, 0);

    const res = await worker.recognize(canvas);
    const rawText = res && res.data && typeof res.data.text === 'string' ? res.data.text : '';
    const lines = rawText
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter((l) => l.length > 0);
    return { lines, cacheSource, error: null };
  }

  window.pkscopeWebOcr = {
    recognizeRgba: function (rgbaBytes, width, height, langCode) {
      const task = pendingChain.then(() =>
        recognizeRgbaInternal(rgbaBytes, width, height, langCode)
      );
      pendingChain = task.catch(() => {});
      return task;
    },
    dispose: async function () {
      if (activeWorker) {
        try {
          await activeWorker.terminate();
        } catch (_) {}
        activeWorker = null;
        activeLang = null;
      }
    },
  };
})();
