/* Kiri — falling-code matrix background
 * mix-blend-mode: screen in CSS means canvas black = visually transparent.
 * Uses requestAnimationFrame with FPS cap and pauses when tab is hidden. */
(function () {
  'use strict';

  /* Respect reduced-motion preference — skip entirely */
  if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;

  var FONT_SIZE = 13;
  var FPS       = 24;
  var INTERVAL  = 1000 / FPS;

  /* Low-end device heuristic — halve FPS and double column spacing */
  var lowEnd = (navigator.hardwareConcurrency != null && navigator.hardwareConcurrency <= 2) ||
               (navigator.deviceMemory        != null && navigator.deviceMemory        <= 2);

  var COL_WIDTH = lowEnd ? 28 : 16;
  if (lowEnd) FPS = 12, INTERVAL = 1000 / FPS;

  /* Mobile: wider columns, lower FPS */
  if (window.innerWidth < 768) {
    COL_WIDTH = 24;
    FPS = 16; INTERVAL = 1000 / FPS;
  }

  var CHARS = '0123456789ABCDEFabcdef{}[]()=+-*.,;:_#|!?<>~^&%'.split('');
  var FADE_A = 0.10;

  var canvas = document.createElement('canvas');
  canvas.id  = 'matrix-bg';
  document.body.appendChild(canvas);
  var ctx = canvas.getContext('2d', { alpha: false });

  var drops  = [];
  var speeds = [];

  function resize() {
    canvas.width  = window.innerWidth;
    canvas.height = window.innerHeight;
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    var n = Math.ceil(canvas.width / COL_WIDTH);
    for (var i = drops.length; i < n; i++) {
      drops[i]  = -(Math.random() * (canvas.height / FONT_SIZE) * 2.0);
      speeds[i] =  0.22 + Math.random() * 0.70;
    }
    drops.length  = n;
    speeds.length = n;
  }

  var _rt;
  window.addEventListener('resize', function () {
    clearTimeout(_rt); _rt = setTimeout(resize, 200);
  });
  resize();

  function rnd() { return CHARS[(Math.random() * CHARS.length) | 0]; }

  var lastTime  = 0;
  var paused    = false;
  var rafId     = null;

  /* Page Visibility API — pause rendering when tab is hidden */
  document.addEventListener('visibilitychange', function () {
    paused = document.hidden;
    if (!paused && rafId === null) rafId = requestAnimationFrame(loop);
  });

  function draw() {
    var w = canvas.width, h = canvas.height;
    ctx.fillStyle = 'rgba(0,0,0,' + FADE_A + ')';
    ctx.fillRect(0, 0, w, h);

    ctx.font         = FONT_SIZE + 'px "JetBrains Mono",ui-monospace,monospace';
    ctx.textBaseline = 'top';

    var n = drops.length;
    for (var i = 0; i < n; i++) {
      var y = (drops[i] | 0) * FONT_SIZE;
      if (y >= -FONT_SIZE && y < h) {
        var flash = Math.random() < 0.025;

        ctx.fillStyle = flash ? '#ffffff' : '#bae6fd';
        ctx.fillText(rnd(), i * COL_WIDTH, y);

        if (y >= FONT_SIZE) {
          ctx.fillStyle = flash ? '#e0f2fe' : '#3b82f6';
          ctx.fillText(rnd(), i * COL_WIDTH, y - FONT_SIZE);
        }
        if (y >= FONT_SIZE * 2) {
          ctx.fillStyle = '#1d4ed8';
          ctx.fillText(rnd(), i * COL_WIDTH, y - FONT_SIZE * 2);
        }
        if (y >= FONT_SIZE * 3) {
          ctx.fillStyle = '#1e3a5f';
          ctx.fillText(rnd(), i * COL_WIDTH, y - FONT_SIZE * 3);
        }
      }
      drops[i] += speeds[i];
      if (drops[i] * FONT_SIZE > h + FONT_SIZE * 10) {
        drops[i]  = -(2 + Math.random() * 30);
        speeds[i] =  0.22 + Math.random() * 0.70;
      }
    }
  }

  function loop(ts) {
    if (paused) { rafId = null; return; }
    rafId = requestAnimationFrame(loop);
    if (ts - lastTime < INTERVAL) return;
    lastTime = ts;
    draw();
  }

  rafId = requestAnimationFrame(loop);
})();
