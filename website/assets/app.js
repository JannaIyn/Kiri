/* Kiri — shared JS */

// ── Floating code snippets (hero background) ───────────────────────────────────
function initFloatingCode() {
  var container = document.querySelector('.hero-code-bg');
  if (!container) return;
  var snippets = [
    'local _0x4f2a = {}',
    'for _i = 1, #_tbl do',
    'if _G["pcall"] == _pcall then',
    'return setmetatable({}, {__index=_ENV})',
    'local _x = (_a + _P) + (_b - _P)',
    'while _state ~= -1 do',
    '_state = _dispatch[_state]()',
    'if false then error("dead") end',
    'local _vm = function(_bc, _k)',
    'table.concat(_buf, "")',
    'string.byte(_s, _i)',
    '_OP[_op](_A, _B, _C)',
    'rawget(_G, "_ENV")',
    'assert(type(pcall)=="function")',
    'local _h = {} for i=0,255 do _h[i]=i end',
    'math.floor(_a / _b)',
    '_reg[_A] = _const[_B]',
    'local _salt = math.random(0,255)',
    'if _k*_k >= 0 then',
    'for _j = 1, #_chunks do',
  ];
  var cols = Math.floor(window.innerWidth / 220);
  cols = Math.max(2, Math.min(cols, 6));
  for (var c = 0; c < cols; c++) {
    var el = document.createElement('span');
    var idx = Math.floor(Math.random() * snippets.length);
    el.textContent = snippets[idx];
    var dur = 18 + Math.random() * 14;
    var delay = -Math.random() * dur;
    el.style.cssText = 'left:' + ((c / cols) * 92 + Math.random() * 6) + '%;' +
      'animation-duration:' + dur + 's;' +
      'animation-delay:' + delay + 's;' +
      'opacity:0;';
    container.appendChild(el);
  }
}

// ── Scroll reveal (Intersection Observer) ─────────────────────────────────────
function initScrollReveal() {
  if (!('IntersectionObserver' in window)) {
    document.querySelectorAll('.reveal').forEach(function (el) {
      el.classList.add('visible');
    });
    return;
  }
  var observer = new IntersectionObserver(function (entries) {
    entries.forEach(function (entry) {
      if (entry.isIntersecting) {
        entry.target.classList.add('visible');
        observer.unobserve(entry.target);
      }
    });
  }, { threshold: 0.12, rootMargin: '0px 0px -40px 0px' });

  document.querySelectorAll('.reveal').forEach(function (el) {
    observer.observe(el);
  });
}

// ── Nav hamburger (standalone overlay) ────────────────────────────────────────
document.addEventListener('DOMContentLoaded', function () {
  var ham   = document.querySelector('.hamburger');
  var links = document.getElementById('nav-mob-items') || document.querySelector('.nav-links');

  if (ham && links) {
    var _icons = {
      '/':          '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9l9-7 9 7v11a2 2 0 01-2 2H5a2 2 0 01-2-2z"/><polyline points="9 22 9 12 15 12 15 22"/></svg>',
      '/obfuscate': '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>',
      '/faq':        '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M9.09 9a3 3 0 015.83 1c0 2-3 3-3 3"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
      '/status':     '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>',
      '/changelog':  '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>',
      '/tos':        '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 2H6a2 2 0 00-2 2v16a2 2 0 002 2h12a2 2 0 002-2V8z"/><polyline points="14 2 14 8 20 8"/></svg>',
      '/privacy':    '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="11" width="18" height="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0110 0v4"/></svg>',
    };
    var _discordIcon = '<svg width="13" height="10" viewBox="-0.5 2 15.2 12.5" overflow="visible" fill="currentColor"><path d="M13.545 2.907a13.227 13.227 0 0 0-3.257-1.011.05.05 0 0 0-.052.025c-.141.25-.297.577-.406.833a12.19 12.19 0 0 0-3.658 0 8.258 8.258 0 0 0-.412-.833.051.051 0 0 0-.052-.025c-1.125.194-2.22.534-3.257 1.011a.041.041 0 0 0-.021.018C.356 6.024-.213 9.047.066 12.032c.001.014.01.028.021.037a13.276 13.276 0 0 0 3.995 2.02.05.05 0 0 0 .056-.019 8.999 8.999 0 0 0 .779-1.267.05.05 0 0 0-.028-.069 8.765 8.765 0 0 1-1.248-.595.05.05 0 0 1-.005-.083c.084-.063.168-.129.248-.195a.05.05 0 0 1 .051-.007c2.619 1.196 5.454 1.196 8.041 0a.052.052 0 0 1 .053.007c.08.066.164.132.248.195a.051.051 0 0 1-.004.083 8.254 8.254 0 0 1-1.249.594.05.05 0 0 0-.03.07c.24.465.515.909.817 1.267a.05.05 0 0 0 .056.019 13.235 13.235 0 0 0 4.001-2.02.049.049 0 0 0 .021-.037c.334-3.451-.559-6.449-2.366-9.106a.034.034 0 0 0-.02-.019zm-8.198 7.307c-.789 0-1.438-.724-1.438-1.612 0-.889.637-1.613 1.438-1.613.807 0 1.45.73 1.438 1.613 0 .888-.637 1.612-1.438 1.612zm5.316 0c-.788 0-1.438-.724-1.438-1.612 0-.889.637-1.613 1.438-1.613.807 0 1.451.73 1.438 1.613 0 .888-.631 1.612-1.438 1.612z"/></svg>';

    var linkRows = Array.from(links.querySelectorAll('a:not(.nav-cta)')).map(function (a) {
      var href = a.getAttribute('href');
      var icon = href.startsWith('http') ? _discordIcon : (_icons[href] || '');
      var ext  = a.target === '_blank' ? ' target="_blank" rel="noopener"' : '';
      return '<a href="' + href + '"' + ext + '>' + icon + a.textContent.trim() + '</a>';
    }).join('');

    var curPath = location.pathname.replace(/\/$/, '') || '/';
    var overlay = document.createElement('div');
    overlay.id = 'mobile-overlay';
    overlay.innerHTML =
      '<div class="mob-drawer">' +
        '<div class="mob-drawer-header">' +
          '<span class="mob-drawer-title">Menu</span>' +
          '<button class="mob-drawer-close" aria-label="Close menu">' +
            '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>' +
          '</button>' +
        '</div>' +
        '<div class="mob-links">' + linkRows + '</div>' +
        '<div class="mob-footer"><a href="/auth/login" class="mob-cta" id="mob-login-btn">Login →</a></div>' +
      '</div>';
    document.body.appendChild(overlay);
    overlay.querySelectorAll('.mob-links a').forEach(function (a) {
      if ((a.getAttribute('href').replace(/\/$/, '') || '/') === curPath)
        a.classList.add('active');
    });

    function openNav() {
      overlay.classList.add('open');
      ham.classList.add('open');
      document.body.classList.add('nav-open');
    }
    function closeNav() {
      overlay.classList.remove('open');
      ham.classList.remove('open');
      document.body.classList.remove('nav-open');
    }

    ham.addEventListener('click', function () {
      overlay.classList.contains('open') ? closeNav() : openNav();
    });
    // Close button inside drawer header
    overlay.querySelector('.mob-drawer-close').addEventListener('click', closeNav);
    // Click on backdrop (outside drawer) closes
    overlay.addEventListener('click', function (e) {
      if (!e.target.closest('.mob-drawer')) closeNav();
    });
    overlay.querySelectorAll('.mob-links a').forEach(function (a) { a.addEventListener('click', closeNav); });
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape') closeNav(); });
  }

  // Mark active nav link
  var path = location.pathname.replace(/\/$/, '') || '/';
  document.querySelectorAll('.nav-links a').forEach(function (a) {
    var href = a.getAttribute('href').replace(/\/$/, '') || '/';
    if (href === path) a.classList.add('active');
  });

  // ── Nav login button — hydrate with session state ──────────────────────────
  (async function initNavAuth() {
    var btn    = document.getElementById('nav-login-btn');
    var mobBtn = document.getElementById('mob-login-btn');
    if (!btn) return;
    try {
      var res  = await fetch('/api/me', { credentials: 'same-origin' });
      if (!res.ok) return;
      var data  = await res.json();
      var label = data.username || 'Account';
      var planLabel = data.premium ? 'Premium' : 'Free';
      var planCls   = data.premium ? ' nav-dd-badge-premium' : '';

      // ── Avatar circle ──
      if (data.avatar_url) {
        btn.innerHTML = '<img src="' + data.avatar_url + '" alt="' + label + '" />';
        btn.className = 'nav-avatar-btn';
      } else {
        btn.textContent = label.charAt(0).toUpperCase();
        btn.className   = 'nav-avatar-btn nav-avatar-initial';
      }
      btn.removeAttribute('href');
      btn.removeAttribute('style');

      // ── Wrap in relative container ──
      var wrap = document.createElement('div');
      wrap.className = 'nav-avatar-wrap';
      btn.parentNode.insertBefore(wrap, btn);
      wrap.appendChild(btn);

      // ── Build dropdown ──
      var avatarHtml = data.avatar_url
        ? '<img src="' + data.avatar_url + '" class="nav-dd-avatar" alt="" />'
        : '<div class="nav-dd-avatar nav-dd-avatar-initial">' + label.charAt(0).toUpperCase() + '</div>';

      var ICO_ACCT = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>';
      var ICO_OUT  = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/></svg>';

      var dd = document.createElement('div');
      dd.className = 'nav-dropdown';
      dd.innerHTML =
        '<div class="nav-dd-header">' +
          avatarHtml +
          '<div class="nav-dd-info">' +
            '<div class="nav-dd-name">' + label + '</div>' +
            '<span class="nav-dd-badge' + planCls + '">' + planLabel + '</span>' +
          '</div>' +
        '</div>' +
        '<div class="nav-dd-divider"></div>' +
        '<a href="/account" class="nav-dd-item">' + ICO_ACCT + 'Account</a>' +
        '<a href="/auth/logout" class="nav-dd-item nav-dd-logout">' + ICO_OUT + 'Log Out</a>';
      wrap.appendChild(dd);

      // ── Toggle on click, close on outside click ──
      btn.addEventListener('click', function(e) {
        e.preventDefault();
        wrap.classList.toggle('open');
      });
      document.addEventListener('click', function(e) {
        if (!wrap.contains(e.target)) wrap.classList.remove('open');
      });

      // ── Mobile nav link ──
      if (mobBtn) { mobBtn.textContent = label; mobBtn.href = '/account'; }
    } catch (_) {}
  })();

  // ── Theme toggle ────────────────────────────────────────────────────────────
  var _SUN = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg>';
  var _MOON = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1111.21 3 7 7 0 0021 12.79z"/></svg>';

  function _setThemeIcon(btn, isLight) {
    btn.innerHTML = isLight ? _MOON : _SUN;
    btn.title = isLight ? 'Switch to dark mode' : 'Switch to light mode';
  }

  var _themeBtn = document.getElementById('theme-toggle');
  if (_themeBtn) {
    var _isLight = document.documentElement.classList.contains('light');
    _setThemeIcon(_themeBtn, _isLight);
    _themeBtn.addEventListener('click', function () {
      _isLight = document.documentElement.classList.toggle('light');
      try { localStorage.setItem('nmk_theme', _isLight ? 'light' : 'dark'); } catch(e) {}
      _setThemeIcon(_themeBtn, _isLight);
    });
  }

  // FAQ accordion
  document.querySelectorAll('.faq-q').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var item = btn.closest('.faq-item');
      var isOpen = item.classList.contains('open');
      document.querySelectorAll('.faq-item.open').forEach(function (o) { o.classList.remove('open'); });
      if (!isOpen) item.classList.add('open');
    });
  });

  // Live stats counter (home page)
  var statObf = document.getElementById('stat-obf');
  if (statObf) {
    var lastValue = null;

    function animateTo(el, target) {
      var suffix = el.dataset.suffix || '';
      var from   = lastValue !== null ? lastValue : 0;
      if (from === target) return;
      var duration = 900, steps = 45;
      var interval = duration / steps;
      var inc = (target - from) / steps;
      var cur = from, i = 0;
      var timer = setInterval(function () {
        i++;
        cur = i >= steps ? target : Math.round(from + inc * i);
        el.textContent = cur.toLocaleString() + suffix;
        if (i >= steps) { clearInterval(timer); lastValue = target; }
      }, interval);
    }

    async function fetchObfStats() {
      try {
        var r = await fetch('/api/stats');
        if (!r.ok) return;
        var d = await r.json();
        var count = d.obfuscated || 0;
        if (count !== lastValue) animateTo(statObf, count);
      } catch (_) {}
    }

    fetchObfStats();
    setInterval(fetchObfStats, 30000);
  }

  // Init extras
  initFloatingCode();
  initScrollReveal();
});

// ── Error prettifier (mirrors bot.py _prettify_obf_error) ─────────────────────
function _prettifyObfError(detail) {
  // Strip API wrapper prefix
  var raw = detail.replace(/^Obfuscation failed:\s*/i, '').trim();

  // Pre-subprocess short messages
  if (/timed? ?out/i.test(raw))
    return { title: 'Timed Out', body: 'The script took too long to process (90 s limit). Try a smaller or simpler script.', hint: '' };

  if (!raw.startsWith('Exit `'))
    return { title: '', body: raw, hint: '' };

  // Extract stderr from fenced block
  var m = raw.match(/```\n([\s\S]*?)\n```/);
  var stderr = m ? m[1].trim() : '';
  if (!stderr || stderr === '(no output)')
    return { title: 'Unexpected Exit', body: 'The obfuscator exited with no output.', hint: '' };

  // First non-empty line is the real error
  var primary = '';
  var lines = stderr.split('\n');
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].trim()) { primary = lines[i].trim(); break; }
  }

  // Strip Lua binary / file path prefixes:  "/nix/store/.../lua: " and "./obfuscator/foo.lua:37: "
  primary = primary.replace(/^(?:\/[^:]+:\s+|\.\/[^:]+:\d+:\s+)+/, '');

  // Parse / syntax errors with line number
  var pm = primary.match(/^parse error\s+(?:near\s+\S+\s+)?(?:line\s+)?(\d+)[:\s]+(.+)/i);
  if (pm) {
    var lineNo = pm[1], detail2 = pm[2].trim();
    var hint = '';
    if (/expected/i.test(detail2) && /eof/i.test(detail2))
      hint = 'Something is missing — check for unclosed parentheses, brackets, or a missing `end`.';
    else if (/expected/i.test(detail2))
      hint = 'Check for a typo or missing keyword near this line.';
    return { title: 'Syntax error on line ' + lineNo, body: detail2, hint: hint };
  }

  if (/^parse error/i.test(primary)) {
    var d = primary.replace(/^parse error\s*:?\s*/i, '').trim();
    return { title: 'Syntax error', body: d || 'in your script.', hint: '' };
  }

  if (/attempt to/i.test(primary))
    return { title: 'Internal compilation error', body: primary, hint: '' };

  if (/stack overflow/i.test(primary))
    return { title: 'Stack overflow', body: 'Your script is too deeply nested to obfuscate.', hint: '' };

  if (/not enough memory|out of memory/i.test(primary))
    return { title: 'Out of memory', body: 'Your script may be too large or too complex.', hint: '' };

  // Generic fallback — clean first line
  return { title: '', body: primary || 'An unknown error occurred.', hint: '' };
}

function _renderError(detail) {
  var p = _prettifyObfError(detail);
  var html = '';
  if (p.title)
    html += '<span class="err-title">' + _esc(p.title) + '</span>';
  if (p.body)
    html += '<span class="err-body">' + _esc(p.body) + '</span>';
  if (p.hint)
    html += '<span class="err-hint">' + _esc(p.hint) + '</span>';
  return html || _esc(detail);
}

function _esc(s) {
  return s.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
}

// ── API client ─────────────────────────────────────────────────────────────────
var API_BASE = '';

async function apiRequest(method, path, body, key) {
  var headers = {};
  if (key) headers['X-API-Key'] = key;

  var opts = { method: method, headers: headers };
  if (body instanceof FormData) {
    opts.body = body;
  } else if (body) {
    headers['Content-Type'] = 'application/json';
    opts.body = JSON.stringify(body);
  }

  var res = await fetch(API_BASE + path, opts);
  var data = await res.json().catch(function () { return { detail: 'Invalid server response' }; });
  return { ok: res.ok, status: res.status, data: data };
}

// ── Obfuscator page ────────────────────────────────────────────────────────────
function initObfuscatorPage() {
  var loginView   = document.getElementById('auth-login-view');
  var userView    = document.getElementById('auth-user-view');
  var userAvatar  = document.getElementById('user-avatar');
  var userName    = document.getElementById('user-name');
  var userTier    = document.getElementById('user-tier');

  if (!loginView) return;

  var tabFile     = document.getElementById('tab-file');
  var tabCode     = document.getElementById('tab-code');
  var paneFile    = document.getElementById('pane-file');
  var paneCode    = document.getElementById('pane-code');
  var dropzone    = document.getElementById('dropzone');
  var fileInput   = document.getElementById('file-input');
  var fileLabel   = document.getElementById('file-name');
  var codeInput   = document.getElementById('code-input');
  var levelSel    = document.getElementById('level');
  var darkluaSel  = document.getElementById('darklua-mode');
  var obfBtn      = document.getElementById('obf-btn');
  var spinner     = document.getElementById('spinner');
  var alertErr    = document.getElementById('alert-err');
  var alertOk     = document.getElementById('alert-ok');
  var outCode     = document.getElementById('output-code');
  var outPlaceholder = document.getElementById('output-placeholder');
  var pasteBtn    = document.getElementById('paste-btn');
  var clearBtn    = document.getElementById('clear-btn');
  var copyBtn     = document.getElementById('copy-btn');
  var downloadBtn = document.getElementById('download-btn');
  var usedEl      = document.getElementById('used-count');
  var limitEl     = document.getElementById('limit-count');
  var usageFill   = document.getElementById('usage-fill');
  var cdEl        = document.getElementById('cooldown');
  var premBadge   = document.getElementById('prem-badge');

  var tabBatch       = document.getElementById('tab-batch');
  var paneBatch      = document.getElementById('pane-batch');
  var batchDropzone  = document.getElementById('batch-dropzone');
  var batchFileInput = document.getElementById('batch-file-input');
  var batchFileLabel = document.getElementById('batch-file-name');
  var batchSummary   = document.getElementById('batch-summary');

  var presetSection  = document.getElementById('preset-section');
  var presetSelect   = document.getElementById('preset-select');
  var presetCountEl  = document.getElementById('preset-count');
  var presetDelBtn   = document.getElementById('preset-del-btn');
  var presetNameIn   = document.getElementById('preset-name');
  var presetSaveBtn  = document.getElementById('preset-save-btn');
  var presetMsgEl    = document.getElementById('preset-msg');

  var _isLoggedIn    = false;
  var _isPremUser    = false;
  var _batchZipB64   = null;
  var _presetsCache  = [];
  var _presetsLoaded = false;

  // Show auth error from OAuth redirect (?auth_error=...)
  var _authErr = new URLSearchParams(location.search).get('auth_error');
  if (_authErr && alertErr) {
    var _authErrMap = {
      'blacklisted':           'Your account is blacklisted from the obfuscator.',
      'invalid_state':         'Login session expired — please try again.',
      'token_exchange_failed': 'Could not connect to Discord. Try again.',
      'internal':              'An internal error occurred. Please try again.',
      'access_denied':         'Login was cancelled.',
    };
    alertErr.innerHTML = _esc(_authErrMap[_authErr] || ('Login failed: ' + _authErr));
    alertErr.classList.add('visible');
    history.replaceState({}, '', '/obfuscate');
  }

  function switchTab(tab) {
    tabFile.classList.toggle('active', tab === 'file');
    tabCode.classList.toggle('active', tab === 'code');
    if (tabBatch) tabBatch.classList.toggle('active', tab === 'batch');
    paneFile.classList.toggle('active', tab === 'file');
    paneCode.classList.toggle('active', tab === 'code');
    if (paneBatch) paneBatch.classList.toggle('active', tab === 'batch');
    if (obfBtn) {
      obfBtn.querySelector('.btn-label').textContent = tab === 'batch' ? 'Obfuscate Batch' : 'Obfuscate';
    }
    // Reset batch output when leaving batch tab
    if (tab !== 'batch' && batchSummary) {
      batchSummary.style.display = 'none';
      _batchZipB64 = null;
    }
  }
  if (tabFile)  tabFile.addEventListener('click',  function () { switchTab('file'); });
  if (tabCode)  tabCode.addEventListener('click',  function () { switchTab('code'); });
  if (tabBatch) tabBatch.addEventListener('click', function () { switchTab('batch'); });

  var selectedFile = null;
  if (dropzone && fileInput) {
    dropzone.addEventListener('click', function () { fileInput.click(); });
    dropzone.addEventListener('dragover', function (e) { e.preventDefault(); dropzone.classList.add('drag-over'); });
    dropzone.addEventListener('dragleave', function () { dropzone.classList.remove('drag-over'); });
    dropzone.addEventListener('drop', function (e) {
      e.preventDefault(); dropzone.classList.remove('drag-over');
      var f = e.dataTransfer.files[0];
      if (f) pickFile(f);
    });
    fileInput.addEventListener('change', function () { if (fileInput.files[0]) pickFile(fileInput.files[0]); });
  }

  function pickFile(f) {
    if (!/\.(lua|txt)$/i.test(f.name)) { showErr('Only .lua or .txt files are accepted.'); return; }
    selectedFile = f;
    if (fileLabel) { fileLabel.textContent = f.name; fileLabel.style.display = 'block'; }
  }

  var selectedZip = null;
  if (batchDropzone && batchFileInput) {
    batchDropzone.addEventListener('click', function () { batchFileInput.click(); });
    batchDropzone.addEventListener('dragover', function (e) { e.preventDefault(); batchDropzone.classList.add('drag-over'); });
    batchDropzone.addEventListener('dragleave', function () { batchDropzone.classList.remove('drag-over'); });
    batchDropzone.addEventListener('drop', function (e) {
      e.preventDefault(); batchDropzone.classList.remove('drag-over');
      var f = e.dataTransfer.files[0];
      if (f) pickZip(f);
    });
    batchFileInput.addEventListener('change', function () { if (batchFileInput.files[0]) pickZip(batchFileInput.files[0]); });
  }

  function pickZip(f) {
    if (!/\.zip$/i.test(f.name)) { showErr('Only .zip files are accepted for batch.'); return; }
    selectedZip = f;
    if (batchFileLabel) { batchFileLabel.textContent = f.name + ' (' + (f.size / 1024).toFixed(0) + ' KB)'; batchFileLabel.style.display = 'block'; }
  }

  function showErr(msg, isApiErr) {
    alertErr.innerHTML = isApiErr ? _renderError(msg) : _esc(msg);
    alertErr.classList.add('visible');
    alertOk.style.display = 'none';
  }
  function showOk(msg)  { alertOk.textContent = msg; alertOk.style.display = 'block'; alertErr.classList.remove('visible'); }
  function hideAlerts() { alertErr.classList.remove('visible'); alertOk.style.display = 'none'; }

  async function refreshUsage() {
    var res = await apiRequest('GET', '/api/me', null, null);
    if (!res.ok) {
      _isLoggedIn = false;
      _isPremUser = false;
      _presetsLoaded = false;
      if (loginView) loginView.style.display = '';
      if (userView)  userView.style.display  = 'none';
      if (presetSection) presetSection.style.display = 'none';
      if (premBadge) { premBadge.textContent = '—'; premBadge.className = 'badge'; premBadge.style.background = 'rgba(148,163,184,.1)'; premBadge.style.color = 'var(--muted)'; }
      if (cdEl)      { cdEl.textContent = '—'; cdEl.style.color = ''; }
      return;
    }
    var data = res.data;
    _isLoggedIn = true;
    _isPremUser = Boolean(data.premium);
    if (loginView) loginView.style.display = 'none';
    if (userView)  userView.style.display  = '';
    if (presetSection) presetSection.style.display = '';
    if (userAvatar && data.avatar_url) { userAvatar.src = data.avatar_url; userAvatar.style.display = 'block'; }
    if (userName)  userName.textContent = data.username || ('User #' + data.uid);
    if (userTier) {
      userTier.textContent = data.premium ? '✦ Premium' : 'Free plan';
      userTier.style.color = data.premium ? 'var(--accent-light)' : 'var(--muted)';
    }
    if (usedEl)  usedEl.textContent  = data.daily_used  != null ? data.daily_used  : '-';
    if (limitEl) limitEl.textContent = data.daily_limit === null ? '∞' : (data.daily_limit != null ? data.daily_limit : '-');
    if (usageFill && data.daily_limit) {
      var pct = Math.min(100, (data.daily_used / data.daily_limit) * 100);
      usageFill.style.width = pct + '%';
      usageFill.style.background = pct >= 80
        ? 'linear-gradient(90deg, #f59e0b, #ef4444)'
        : 'linear-gradient(90deg, var(--accent), var(--accent-light))';
    }
    if (cdEl) {
      var cd = Math.ceil(data.cooldown_remaining || 0);
      cdEl.textContent = cd > 0 ? cd + 's cooldown' : 'Ready';
      cdEl.style.color = cd > 0 ? 'var(--yellow)' : 'var(--green)';
    }
    if (premBadge) {
      premBadge.textContent = data.premium ? 'Premium' : 'Free';
      premBadge.className = 'badge ' + (data.premium ? 'badge-purple' : '');
      premBadge.style.background = data.premium ? '' : 'rgba(148,163,184,.1)';
      premBadge.style.color = '';
    }
    if (!_presetsLoaded) {
      _presetsLoaded = true;
      loadPresets();
    }
  }

  var codeLines = document.getElementById('code-lines');
  var codeChars = document.getElementById('code-chars');
  var MAX_BYTES = 2 * 1024 * 1024;
  var FREE_BYTES = 100 * 1024;

  function updateCodeMeta() {
    if (!codeInput || !codeLines || !codeChars) return;
    var val = codeInput.value;
    var bytes = new TextEncoder().encode(val).length;
    var lines = val === '' ? 0 : val.split('\n').length;
    codeLines.textContent = lines + (lines === 1 ? ' line' : ' lines');
    var kb = (bytes / 1024).toFixed(1);
    var pct = bytes / MAX_BYTES;
    if (bytes > MAX_BYTES) {
      codeChars.textContent = kb + ' KB / 2 MB — OVER LIMIT';
      codeChars.className = 'danger';
    } else if (bytes > FREE_BYTES) {
      codeChars.textContent = kb + ' KB / 100 KB free · 2 MB premium';
      codeChars.className = 'warn';
    } else if (pct >= 0.8) {
      codeChars.textContent = kb + ' KB / 100 KB';
      codeChars.className = 'warn';
    } else {
      codeChars.textContent = kb + ' KB / 100 KB';
      codeChars.className = '';
    }
  }

  if (codeInput) {
    codeInput.addEventListener('input', updateCodeMeta);
    updateCodeMeta();
  }

  if (pasteBtn) {
    pasteBtn.addEventListener('click', async function () {
      try {
        var text = await navigator.clipboard.readText();
        if (text) {
          codeInput.value = text;
          codeInput.focus();
          updateCodeMeta();
          var orig = pasteBtn.innerHTML;
          pasteBtn.innerHTML = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="var(--green)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg> Pasted!';
          pasteBtn.style.color = 'var(--green)';
          pasteBtn.style.borderColor = 'rgba(34,197,94,0.4)';
          setTimeout(function () { pasteBtn.innerHTML = orig; pasteBtn.style.color = ''; pasteBtn.style.borderColor = ''; }, 1600);
        }
      } catch (_) {
        codeInput.focus();
        document.execCommand('paste');
      }
    });
  }

  if (clearBtn) {
    clearBtn.addEventListener('click', function () {
      if (!codeInput.value) return;
      codeInput.value = '';
      codeInput.focus();
      updateCodeMeta();
      var orig = clearBtn.innerHTML;
      clearBtn.innerHTML = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="var(--accent)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg> Cleared';
      clearBtn.style.color = 'var(--accent-light)';
      clearBtn.style.borderColor = 'var(--accent-border)';
      setTimeout(function () { clearBtn.innerHTML = orig; clearBtn.style.color = ''; clearBtn.style.borderColor = ''; }, 1400);
    });
  }

  // ── Protection layer toggle-all control ────────────────────────────────────
  var layerToggleAll = document.getElementById('layer-toggle-all');
  function _allLayersEnabled() {
    return Array.from(document.querySelectorAll('.layer-cb')).every(function (cb) { return cb.checked; });
  }
  function _syncLayerToggleLabel() {
    if (layerToggleAll) {
      layerToggleAll.textContent = _allLayersEnabled() ? 'Disable all' : 'Enable all';
    }
  }
  if (layerToggleAll) {
    document.querySelectorAll('.layer-cb').forEach(function (cb) {
      cb.addEventListener('change', _syncLayerToggleLabel);
    });
    layerToggleAll.addEventListener('click', function () {
      var shouldEnable = !_allLayersEnabled();
      document.querySelectorAll('.layer-cb').forEach(function (cb) { cb.checked = shouldEnable; });
      _syncLayerToggleLabel();
    });
  }

  // ── Presets management ──────────────────────────────────────────────────────
  var _presetMsgTimer = null;
  function showPresetMsg(text, isErr) {
    if (!presetMsgEl) return;
    if (_presetMsgTimer) clearTimeout(_presetMsgTimer);
    presetMsgEl.textContent = text;
    presetMsgEl.className = 'text-xs mt-2 ' + (isErr ? 'preset-msg-err' : 'preset-msg-ok');
    presetMsgEl.style.display = 'block';
    _presetMsgTimer = setTimeout(function () {
      presetMsgEl.style.display = 'none';
    }, 3500);
  }

  function renderPresets(data, selectedName) {
    if (!presetSelect) return;
    _presetsCache = Array.isArray(data && data.presets) ? data.presets : [];
    var count = data && data.count != null ? data.count : _presetsCache.length;
    var limit = data && data.limit != null ? data.limit : (_isPremUser ? 10 : 3);
    if (presetCountEl) presetCountEl.textContent = count + ' / ' + limit;

    var prevVal = selectedName !== undefined ? selectedName : presetSelect.value;
    presetSelect.innerHTML = '<option value="">' + (_presetsCache.length ? 'Select a preset…' : 'No saved presets yet') + '</option>';
    var matchedVal = '';
    _presetsCache.forEach(function (p) {
      var opt = document.createElement('option');
      opt.value = p.name;
      var lvlLabel = p.level === 'ultra' ? 'Ultra' : 'Basic';
      var offCount = Array.isArray(p.disabled_layers) ? p.disabled_layers.length : 0;
      opt.textContent = p.name + ' (' + lvlLabel + (offCount ? ' · ' + offCount + ' off' : '') + ')';
      presetSelect.appendChild(opt);
      if (prevVal && p.name.toLowerCase() === String(prevVal).toLowerCase()) {
        matchedVal = p.name;
      }
    });
    presetSelect.value = matchedVal;
    if (presetDelBtn) presetDelBtn.disabled = !matchedVal;
  }

  async function loadPresets(selectedName) {
    if (!presetSection || !_isLoggedIn) return;
    var res = await apiRequest('GET', '/api/presets', null, null);
    if (res.ok) renderPresets(res.data, selectedName);
  }

  function applyPreset(name) {
    if (!name) {
      if (presetDelBtn) presetDelBtn.disabled = true;
      return;
    }
    var p = _presetsCache.find(function (item) { return item.name.toLowerCase() === name.toLowerCase(); });
    if (!p) {
      if (presetDelBtn) presetDelBtn.disabled = true;
      return;
    }
    if (presetDelBtn) presetDelBtn.disabled = false;
    if (presetNameIn) presetNameIn.value = p.name;

    var disabledSet = new Set(Array.isArray(p.disabled_layers) ? p.disabled_layers : []);
    document.querySelectorAll('.layer-cb').forEach(function (cb) {
      cb.checked = !disabledSet.has(cb.value);
    });
    _syncLayerToggleLabel();

    if (levelSel) {
      if (p.level === 'ultra' && !_isPremUser) {
        levelSel.value = '1';
        showPresetMsg('Loaded layers from "' + p.name + '" (Ultra requires Premium).', true);
        return;
      }
      levelSel.value = p.level === 'ultra' ? '3' : '1';
    }
    showPresetMsg('Loaded preset "' + p.name + '".', false);
  }

  async function handleSavePreset() {
    if (!_isLoggedIn || !presetNameIn || !presetSaveBtn) return;
    var name = presetNameIn.value.trim().slice(0, 32);
    if (!name) {
      showPresetMsg('Enter a preset name first.', true);
      presetNameIn.focus();
      return;
    }
    var disabledLayers = [];
    document.querySelectorAll('.layer-cb').forEach(function (cb) {
      if (!cb.checked) disabledLayers.push(cb.value);
    });
    var levelVal = levelSel && levelSel.value === '3' ? 'ultra' : 'basic';

    presetSaveBtn.disabled = true;
    var origText = presetSaveBtn.textContent;
    presetSaveBtn.textContent = 'Saving…';
    var res = await apiRequest('POST', '/api/presets', {
      name: name,
      level: levelVal,
      disabled_layers: disabledLayers,
    }, null);
    presetSaveBtn.disabled = false;
    presetSaveBtn.textContent = origText;

    if (!res.ok) {
      showPresetMsg((res.data && res.data.detail) || 'Could not save preset.', true);
      return;
    }
    renderPresets(res.data, (res.data.preset && res.data.preset.name) || name);
    showPresetMsg((res.data.updated ? 'Updated' : 'Saved') + ' preset "' + name + '".', false);
  }

  async function handleDeletePreset() {
    if (!_isLoggedIn || !presetSelect || !presetDelBtn) return;
    var name = presetSelect.value;
    if (!name) return;

    presetDelBtn.disabled = true;
    var origText = presetDelBtn.textContent;
    presetDelBtn.textContent = 'Deleting…';
    var res = await apiRequest('POST', '/api/presets/delete', { name: name }, null);
    presetDelBtn.textContent = origText;

    if (!res.ok) {
      presetDelBtn.disabled = false;
      showPresetMsg((res.data && res.data.detail) || 'Could not delete preset.', true);
      return;
    }
    if (presetNameIn && presetNameIn.value.trim().toLowerCase() === name.toLowerCase()) {
      presetNameIn.value = '';
    }
    renderPresets(res.data, '');
    showPresetMsg('Deleted preset "' + name + '".', false);
  }

  if (presetSelect)  presetSelect.addEventListener('change', function () { applyPreset(presetSelect.value); });
  if (presetSaveBtn) presetSaveBtn.addEventListener('click', handleSavePreset);
  if (presetDelBtn)  presetDelBtn.addEventListener('click', handleDeletePreset);
  if (presetNameIn) {
    presetNameIn.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') {
        e.preventDefault();
        handleSavePreset();
      }
    });
  }

  refreshUsage();

  var lastFilename = 'obfuscated.lua';
  var resultStatsEl = document.getElementById('obf-result-stats');

  function _showResultStats(inputBytes, outputBytes, elapsedMs) {
    if (!resultStatsEl) return;
    var inKb  = (inputBytes  / 1024).toFixed(1);
    var outKb = (outputBytes / 1024).toFixed(1);
    var ratio = inputBytes > 0 ? (outputBytes / inputBytes).toFixed(1) : '—';
    var secs  = (elapsedMs / 1000).toFixed(1);
    resultStatsEl.innerHTML =
      '<span style="color:var(--text)"><span style="color:var(--muted)">Input </span>' + inKb + ' KB</span>' +
      '<span style="color:var(--muted)">→</span>' +
      '<span style="color:var(--text)"><span style="color:var(--muted)">Output </span>' + outKb + ' KB</span>' +
      '<span style="color:var(--muted)">·</span>' +
      '<span style="color:var(--text)"><span style="color:var(--muted)">×</span>' + ratio + ' size</span>' +
      '<span style="color:var(--muted)">·</span>' +
      '<span style="color:var(--text)"><span style="color:var(--muted)">Time </span>' + secs + 's</span>';
    resultStatsEl.style.display = 'flex';
  }

  if (obfBtn) {
    obfBtn.addEventListener('click', async function () {
      hideAlerts();
      if (resultStatsEl) resultStatsEl.style.display = 'none';
      if (!_isLoggedIn) {
        showErr('Please login with Discord first to obfuscate scripts.');
        return;
      }

      // ── Batch ZIP flow ────────────────────────────────────────────────────────
      if (paneBatch && paneBatch.classList.contains('active')) {
        if (!selectedZip) { showErr('Select a .zip file first.'); return; }
        var batchEp = (document.querySelector('meta[name="x-batch-ep"]') || {}).content || '';
        if (!batchEp) { showErr('Configuration error — please refresh the page.'); return; }

        var bForm = new FormData();
        bForm.append('file', selectedZip);
        bForm.append('level', levelSel.value);
        var bDm = darkluaSel ? darkluaSel.value : '';
        if (bDm) bForm.append('darklua_mode', bDm);
        var bDisabled = [];
        document.querySelectorAll('.layer-cb').forEach(function (cb) {
          if (!cb.checked) bDisabled.push(cb.value);
        });
        if (bDisabled.length) bForm.append('disabled_layers', bDisabled.join(','));

        obfBtn.disabled = true;
        spinner.style.display = 'inline-block';
        obfBtn.querySelector('.btn-label').textContent = 'Processing…';
        if (outCode)       { outCode.style.display = 'none'; }
        if (batchSummary)  { batchSummary.style.display = 'none'; }
        if (outPlaceholder){ outPlaceholder.style.display = 'flex'; }
        if (resultStatsEl) { resultStatsEl.style.display = 'none'; }

        var bRes = await apiRequest('POST', batchEp, bForm, null);

        obfBtn.disabled = false;
        spinner.style.display = 'none';
        obfBtn.querySelector('.btn-label').textContent = 'Obfuscate Batch';

        if (!bRes.ok) {
          if (bRes.status === 401) {
            _isLoggedIn = false;
            if (loginView) loginView.style.display = '';
            if (userView)  userView.style.display  = 'none';
            showErr('Your session expired. Please login again.');
            return;
          }
          showErr(bRes.data.detail || 'Batch failed. Try again.', true);
          return;
        }

        var bd = bRes.data;
        _batchZipB64 = bd.zip;
        lastFilename = bd.filename || 'kiri-batch.zip';

        // Build summary
        var sh = '<div style="padding:1rem 1.1rem;border-bottom:1px solid var(--border);">';
        sh += '<div style="font-size:.92rem;font-weight:700;margin-bottom:.4rem;">';
        sh += '<span style="color:var(--green)">✓ ' + bd.ok + ' obfuscated</span>';
        sh += '<span style="color:var(--muted);font-weight:400;"> / ' + bd.total + ' total</span>';
        if (bd.failed_count) sh += ' &nbsp;<span style="color:#ef4444;">✗ ' + bd.failed_count + ' failed</span>';
        sh += '</div>';
        if (bd.failures && bd.failures.length) {
          bd.failures.forEach(function (f) {
            sh += '<div style="font-size:.77rem;padding:.18rem 0;color:var(--muted);display:flex;gap:.4rem;">';
            sh += '<span style="color:#ef4444;flex-shrink:0;">✗</span>';
            sh += '<span><span style="color:var(--text);">' + _esc(f.name) + '</span> — ' + _esc(f.reason) + '</span>';
            sh += '</div>';
          });
        }
        sh += '</div>';
        sh += '<div style="padding:.65rem 1.1rem;font-size:.8rem;color:var(--muted);">Result ready — click <strong style="color:var(--text)">Download</strong> to save the zip.</div>';

        if (outPlaceholder) outPlaceholder.style.display = 'none';
        if (batchSummary)  { batchSummary.innerHTML = sh; batchSummary.style.display = 'block'; }
        showOk('Done! ' + bd.ok + '/' + bd.total + ' files obfuscated — click Download to save.');
        refreshUsage();
        return;
      }

      // ── Single-file flow ─────────────────────────────────────────────────────
      _batchZipB64 = null;

      var isFileTab = paneFile.classList.contains('active');
      var form = new FormData();
      var inputBytes = 0;

      if (isFileTab) {
        if (!selectedFile) { showErr('Select a .lua file first.'); return; }
        form.append('file', selectedFile);
        inputBytes = selectedFile.size;
      } else {
        var code = codeInput.value.trim();
        if (!code) { showErr('Paste your Lua code first.'); return; }
        form.append('code', code);
        inputBytes = new TextEncoder().encode(code).length;
      }

      form.append('level', levelSel.value);
      var dm = darkluaSel ? darkluaSel.value : '';
      if (dm) form.append('darklua_mode', dm);

      // Collect disabled (unchecked) protection layers
      var disabledLayers = [];
      document.querySelectorAll('.layer-cb').forEach(function (cb) {
        if (!cb.checked) disabledLayers.push(cb.value);
      });
      if (disabledLayers.length) form.append('disabled_layers', disabledLayers.join(','));

      obfBtn.disabled = true;
      spinner.style.display = 'inline-block';
      obfBtn.querySelector('.btn-label').textContent = 'Obfuscating…';
      if (outCode) { outCode.style.display = 'none'; outPlaceholder.style.display = 'flex'; }

      var ep = (document.querySelector('meta[name="x-ep"]') || {}).content || '';
      if (!ep) {
        showErr('Configuration error — please refresh the page.');
        obfBtn.disabled = false; spinner.style.display = 'none';
        obfBtn.querySelector('.btn-label').textContent = 'Obfuscate';
        return;
      }

      var t0 = Date.now();
      var res = await apiRequest('POST', ep, form, null);
      var elapsed = Date.now() - t0;

      obfBtn.disabled = false;
      spinner.style.display = 'none';
      obfBtn.querySelector('.btn-label').textContent = 'Obfuscate';

      if (!res.ok) {
        if (res.status === 401) {
          _isLoggedIn = false;
          if (loginView) loginView.style.display = '';
          if (userView)  userView.style.display  = 'none';
          showErr('Your session expired. Please login again.');
          return;
        }
        showErr(res.data.detail || 'Obfuscation failed. Try again.', true);
        return;
      }
      lastFilename = res.data.filename || 'obfuscated.lua';
      outCode.value = res.data.output;
      outCode.style.display = 'block';
      outPlaceholder.style.display = 'none';
      showOk('Done! ' + (res.data.size / 1024).toFixed(1) + ' KB — ' + lastFilename);
      _showResultStats(inputBytes, res.data.size || new TextEncoder().encode(res.data.output).length, elapsed);
      refreshUsage();
    });
  }

  if (copyBtn) {
    copyBtn.addEventListener('click', async function () {
      if (!outCode || !outCode.value) return;
      await navigator.clipboard.writeText(outCode.value).catch(function () {});
      var orig = copyBtn.innerHTML;
      copyBtn.innerHTML = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="var(--green)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg> Copied!';
      copyBtn.style.color = 'var(--green)';
      setTimeout(function () { copyBtn.innerHTML = orig; copyBtn.style.color = ''; }, 1600);
    });
  }

  if (downloadBtn) {
    downloadBtn.addEventListener('click', function () {
      if (_batchZipB64) {
        var binary = atob(_batchZipB64);
        var bytes = new Uint8Array(binary.length);
        for (var i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
        var blob = new Blob([bytes], { type: 'application/zip' });
        var a = document.createElement('a');
        a.href = URL.createObjectURL(blob);
        a.download = lastFilename;
        a.click();
        URL.revokeObjectURL(a.href);
        return;
      }
      if (!outCode || !outCode.value) return;
      var blob = new Blob([outCode.value], { type: 'text/plain' });
      var a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = lastFilename;
      a.click();
      URL.revokeObjectURL(a.href);
    });
  }
}

document.addEventListener('DOMContentLoaded', initObfuscatorPage);
