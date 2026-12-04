/* Kiri — ambient visual effects (cursor spotlight, floating orbs, card shimmer) */
(function () {
  'use strict';

  var reducedMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var isTouch       = window.matchMedia && window.matchMedia('(hover: none)').matches;

  /* Cursor spotlight and ambient orbs removed — background simplified */

  /* ── Card mouse-tracking shimmer (desktop, no reduced-motion) ── */
  if (!isTouch && !reducedMotion) {
    function attachShimmer(card) {
      if (card.dataset.shimmer) return;
      card.dataset.shimmer = '1';
      var sh = document.createElement('div');
      sh.className = 'card-shimmer';
      card.appendChild(sh);

      var rafPending = false;
      var lastPx = 0, lastPy = 0;

      card.addEventListener('mousemove', function (e) {
        var r  = card.getBoundingClientRect();
        lastPx = ((e.clientX - r.left) / r.width)  * 100;
        lastPy = ((e.clientY - r.top)  / r.height) * 100;
        if (rafPending) return;
        rafPending = true;
        requestAnimationFrame(function () {
          sh.style.background = 'radial-gradient(circle at ' + lastPx + '% ' + lastPy + '%,rgba(255,255,255,0.055) 0%,transparent 55%)';
          rafPending = false;
        });
      }, { passive: true });

      card.addEventListener('mouseleave', function () {
        sh.style.background = '';
        rafPending = false;
      });
    }

    function initShimmers() {
      document.querySelectorAll('.card, .price-card').forEach(attachShimmer);
    }

    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', initShimmers);
    } else {
      initShimmers();
    }
  }
})();
