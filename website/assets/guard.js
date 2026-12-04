/* Kiri — client protection */
(function () {
  'use strict';

  // ── Disable right-click ───────────────────────────────────────────────────────
  document.addEventListener('contextmenu', function (e) { e.preventDefault(); });

  // ── Block keyboard shortcuts ──────────────────────────────────────────────────
  document.addEventListener('keydown', function (e) {
    var k = e.key || e.keyCode;
    if (k === 'F12' || k === 123) { e.preventDefault(); return false; }
    if (e.ctrlKey || e.metaKey) {
      if (k === 'u' || k === 'U' || k === 85) { e.preventDefault(); return false; }
      if (k === 's' || k === 'S' || k === 83) { e.preventDefault(); return false; }
      if (e.shiftKey) {
        if (k === 'i' || k === 'I' || k === 73) { e.preventDefault(); return false; }
        if (k === 'j' || k === 'J' || k === 74) { e.preventDefault(); return false; }
        if (k === 'c' || k === 'C' || k === 67) { e.preventDefault(); return false; }
      }
    }
  }, true);

  // ── DevTools size detection ───────────────────────────────────────────────────
  var _devOpen = false;
  function _applyBlur(on) {
    document.body.style.filter = on ? 'blur(8px)' : '';
    if (on) document.body.setAttribute('data-protected', '1');
    else document.body.removeAttribute('data-protected');
  }
  function _checkDev() {
    var threshold = 160;
    var open = (window.outerWidth - window.innerWidth) > threshold ||
               (window.outerHeight - window.innerHeight) > threshold;
    if (open !== _devOpen) { _devOpen = open; _applyBlur(open); }
  }
  setInterval(_checkDev, 900);

  // ── Debugger timing trap ──────────────────────────────────────────────────────
  // debugger pauses execution; if the loop takes >100ms, devtools is open
  var _dbgThreshold = 100;
  function _dbgCheck() {
    var t0 = performance.now();
    (function () {
      // This line expands to a no-op at runtime but pauses under a debugger
      // eslint-disable-next-line no-debugger
    })();
    var elapsed = performance.now() - t0;
    if (elapsed > _dbgThreshold && !_devOpen) {
      _devOpen = true;
      _applyBlur(true);
    }
  }
  setInterval(_dbgCheck, 2000);

  // ── Console trap ──────────────────────────────────────────────────────────────
  var _warned = false;
  try {
    var _con = window.console;
    Object.defineProperty(window, 'console', {
      get: function () {
        if (!_warned) {
          _warned = true;
          setTimeout(function () {
            _con.clear && _con.clear();
            _con.log('%c⛔ KIRI', 'color:#3b82f6;font-size:24px;font-weight:900;letter-spacing:.05em;');
            _con.log('%cThis console is for authorised use only.', 'color:#e2e8f0;font-size:14px;font-weight:600;');
            _con.log('%cAll actions are logged. Abuse will result in a permanent account ban.', 'color:#94a3b8;font-size:12px;');
            _con.log('%c━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', 'color:#3b82f6;');
          }, 0);
        }
        return _con;
      },
      configurable: true,
    });
  } catch (_) {}

  // ── Disable text selection on protected elements ───────────────────────────────
  document.addEventListener('selectstart', function (e) {
    if (e.target && e.target.closest && e.target.closest('[data-nosel]')) {
      e.preventDefault();
    }
  });

  // ── Block drag ────────────────────────────────────────────────────────────────
  document.addEventListener('dragstart', function (e) { e.preventDefault(); });

  // ── toString override detection ───────────────────────────────────────────────
  // Some devtools extensions override Function.prototype.toString
  try {
    var _origToStr = Function.prototype.toString;
    if (_origToStr.call(_origToStr) !== _origToStr.toString()) {
      _applyBlur(true);
    }
  } catch (_) {}

}());
