(async function() {
  var loading = document.getElementById('acct-loading');
  var content = document.getElementById('acct-content');
  var loggedOut = document.getElementById('acct-logged-out');

  function escHtml(s) {
    return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  function renderAccount(data) {
    if (data.avatar_url) {
      var img = document.getElementById('acct-avatar');
      img.src = data.avatar_url;
      img.style.display = '';
      document.getElementById('acct-avatar-placeholder').style.display = 'none';
    } else {
      var ph = document.getElementById('acct-avatar-placeholder');
      ph.textContent = (data.username || '?')[0].toUpperCase();
    }

    document.getElementById('acct-username').textContent = data.username || '—';
    document.getElementById('acct-uid').textContent = 'ID: ' + (data.uid || '');

    var planBadge = document.getElementById('acct-plan-badge');
    if (data.premium) {
      planBadge.textContent = '\u2605 Premium';
      planBadge.className = 'acct-badge premium';
    } else {
      planBadge.textContent = 'Free Plan';
      planBadge.className = 'acct-badge free';
    }

    var premExpEl = document.getElementById('acct-prem-exp');
    if (premExpEl) {
      if (data.premium && data.premium_until) {
        var expDate = new Date(data.premium_until * 1000);
        var daysLeft = Math.max(1, Math.ceil((data.premium_until - Date.now() / 1000) / 86400));
        premExpEl.textContent = 'Premium expires ' + expDate.toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' }) + ' (' + daysLeft + 'd left)';
        premExpEl.style.display = '';
      } else if (data.premium) {
        premExpEl.textContent = 'Permanent Premium access';
        premExpEl.style.display = '';
      } else {
        premExpEl.style.display = 'none';
      }
    }

    var verBadge = document.getElementById('acct-verified-badge');
    if (data.verified) {
      verBadge.textContent = '\u2713 Verified';
      verBadge.className = 'acct-badge verified';
    } else {
      verBadge.textContent = '\u26a0 Not Verified';
      verBadge.className = 'acct-badge unverified';
    }

    var used = data.daily_used || 0;
    var limit = data.daily_limit;
    document.getElementById('acct-used').textContent = used;

    var limitSub = document.getElementById('acct-limit-sub');
    var progressWrap = document.getElementById('acct-progress-wrap');
    var progressFill = document.getElementById('acct-progress-fill');
    if (limit === null || limit === undefined) {
      limitSub.textContent = 'Unlimited';
      progressFill.style.width = '0%';
      progressWrap.style.display = 'none';
    } else {
      progressWrap.style.display = '';
      limitSub.textContent = 'of ' + limit + ' daily';
      var pct = Math.min(100, Math.round((used / limit) * 100));
      progressFill.style.width = pct + '%';
      progressFill.style.background = pct >= 100 ? '#f87171' : (pct >= 80 ? '#fbbf24' : 'var(--accent)');
    }

    var cd = data.cooldown_remaining || 0;
    var cdEl = document.getElementById('acct-cooldown');
    var cdSub = document.getElementById('acct-cooldown-sub');
    if (cd <= 0) {
      cdEl.textContent = 'Ready';
      cdEl.style.color = '#4ade80';
      cdSub.textContent = 'No cooldown active';
    } else {
      var m = Math.floor(cd / 60), s = Math.round(cd % 60);
      cdEl.textContent = m > 0 ? m + 'm ' + s + 's' : s + 's';
      cdEl.style.color = '';
      cdSub.textContent = 'Until next obfuscation';
    }

    var navBadge = document.querySelector('.nav-dd-badge');
    if (navBadge) {
      navBadge.textContent = data.premium ? 'Premium' : 'Free';
      navBadge.className = 'nav-dd-badge' + (data.premium ? ' nav-dd-badge-premium' : '');
    }
  }

  async function fetchAccount() {
    try {
      var res = await fetch('/api/me', { credentials: 'same-origin' });
      return res.ok ? await res.json() : null;
    } catch(_) {
      return null;
    }
  }

  function renderPresetsCard(payload) {
    var countEl = document.getElementById('acct-presets-count');
    var listEl  = document.getElementById('acct-presets-list');
    if (!listEl) return;

    var items = (payload && payload.presets) || [];
    var count = payload && payload.count != null ? payload.count : items.length;
    var limit = payload && payload.limit != null ? payload.limit : 3;
    if (countEl) countEl.textContent = '(' + count + ' / ' + limit + ')';

    if (!items.length) {
      listEl.innerHTML = 'No saved presets yet. Save your favorite level and layer setup on the <a href="/obfuscate" style="color:var(--accent-light);">Obfuscator</a> page.';
      return;
    }

    listEl.innerHTML = '<div class="acct-preset-list">' + items.map(function(p) {
      var lvl = p.level === 'ultra' ? 'Ultra (Level 3)' : 'Basic (Level 1)';
      var disabled = Array.isArray(p.disabled_layers) && p.disabled_layers.length
        ? ' · Off: ' + p.disabled_layers.join(', ')
        : ' · All layers on';
      return '<div class="acct-preset-item">' +
        '<div>' +
          '<div class="acct-preset-name">' + escHtml(p.name) + '</div>' +
          '<div class="acct-preset-meta">' + escHtml(lvl + disabled) + '</div>' +
        '</div>' +
        '<button type="button" class="acct-preset-del" data-preset-del="' + escHtml(p.name) + '">Delete</button>' +
      '</div>';
    }).join('') + '</div>';
  }

  async function loadAccountPresets() {
    var listEl = document.getElementById('acct-presets-list');
    try {
      var res = await fetch('/api/presets', { credentials: 'same-origin' });
      if (!res.ok) {
        if (listEl) listEl.textContent = 'Could not load presets.';
        return;
      }
      renderPresetsCard(await res.json());
    } catch(_) {
      if (listEl) listEl.textContent = 'Could not load presets.';
    }
  }

  var data = await fetchAccount();
  loading.style.display = 'none';

  if (!data || !data.username) {
    loggedOut.style.display = '';
    return;
  }

  content.style.display = '';
  renderAccount(data);
  loadAccountPresets();

  var presetsListEl = document.getElementById('acct-presets-list');
  if (presetsListEl) {
    presetsListEl.addEventListener('click', async function(e) {
      var btn = e.target.closest('[data-preset-del]');
      if (!btn) return;
      var name = btn.getAttribute('data-preset-del');
      if (!name) return;
      btn.disabled = true;
      btn.textContent = 'Deleting…';
      try {
        var res = await fetch('/api/presets/delete', {
          method: 'POST',
          credentials: 'same-origin',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ name: name }),
        });
        if (res.ok) {
          renderPresetsCard(await res.json());
        } else {
          btn.disabled = false;
          btn.textContent = 'Delete';
        }
      } catch(_) {
        btn.disabled = false;
        btn.textContent = 'Delete';
      }
    });
  }

  var redeemForm  = document.getElementById('acct-redeem-form');
  var redeemInput = document.getElementById('acct-redeem-input');
  var redeemBtn   = document.getElementById('acct-redeem-btn');
  var redeemAlert = document.getElementById('acct-redeem-alert');

  function showRedeemAlert(msg, isOk) {
    if (!redeemAlert) return;
    if (isOk) {
      redeemAlert.className = 'alert alert-ok';
      redeemAlert.textContent = msg;
      redeemAlert.style.display = 'block';
    } else {
      redeemAlert.className = 'alert alert-err visible';
      redeemAlert.textContent = msg;
      redeemAlert.style.display = '';
    }
  }

  if (redeemForm && redeemInput && redeemBtn) {
    redeemForm.addEventListener('submit', async function(e) {
      e.preventDefault();
      var key = redeemInput.value.trim().toUpperCase();
      if (!key) {
        showRedeemAlert('Please enter a premium key.', false);
        redeemInput.focus();
        return;
      }

      redeemBtn.disabled = true;
      var origLabel = redeemBtn.textContent;
      redeemBtn.textContent = 'Redeeming…';

      try {
        var res = await fetch('/api/redeem', {
          method: 'POST',
          credentials: 'same-origin',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ key: key }),
        });
        var body = await res.json().catch(function() { return {}; });
        if (!res.ok) {
          showRedeemAlert(body.detail || 'Could not redeem that key.', false);
        } else {
          redeemInput.value = '';
          showRedeemAlert(body.message || 'Premium activated!', true);
          var fresh = await fetchAccount();
          if (fresh && fresh.username) renderAccount(fresh);
          loadAccountPresets();
        }
      } catch(_) {
        showRedeemAlert('Network error — please try again.', false);
      } finally {
        redeemBtn.disabled = false;
        redeemBtn.textContent = origLabel;
      }
    });
  }

  var delBtn        = document.getElementById('acct-delete-btn');
  var delConfirmBox = document.getElementById('acct-delete-confirm-box');
  var delConfirmBtn = document.getElementById('acct-delete-confirm-btn');
  var delCancelBtn  = document.getElementById('acct-delete-cancel-btn');
  var delAlert      = document.getElementById('acct-delete-alert');
  var deletedBanner = document.getElementById('acct-deleted-banner');

  function showDeleteErr(msg) {
    if (!delAlert) return;
    delAlert.className = 'alert alert-err visible';
    delAlert.textContent = msg;
    delAlert.style.display = '';
  }

  if (delBtn && delConfirmBox) {
    delBtn.addEventListener('click', function() {
      delBtn.style.display = 'none';
      delConfirmBox.style.display = '';
      if (delAlert) {
        delAlert.className = 'alert';
        delAlert.style.display = 'none';
      }
    });
  }

  if (delCancelBtn && delConfirmBox && delBtn) {
    delCancelBtn.addEventListener('click', function() {
      delConfirmBox.style.display = 'none';
      delBtn.style.display = '';
    });
  }

  if (delConfirmBtn) {
    delConfirmBtn.addEventListener('click', async function() {
      delConfirmBtn.disabled = true;
      var origLabel = delConfirmBtn.textContent;
      delConfirmBtn.textContent = 'Deleting…';
      if (delCancelBtn) delCancelBtn.disabled = true;

      try {
        var res = await fetch('/api/account/delete', {
          method: 'POST',
          credentials: 'same-origin',
          headers: {
            'Content-Type': 'application/json',
            'X-Requested-With': 'XMLHttpRequest',
          },
          body: '{}',
        });
        var body = await res.json().catch(function() { return {}; });
        if (!res.ok) {
          showDeleteErr(body.detail || 'Could not delete your account data.');
          delConfirmBtn.disabled = false;
          delConfirmBtn.textContent = origLabel;
          if (delCancelBtn) delCancelBtn.disabled = false;
          return;
        }

        content.style.display = 'none';
        loggedOut.style.display = '';
        if (deletedBanner) {
          deletedBanner.textContent = body.message || 'Your stored account data has been permanently deleted.';
          deletedBanner.style.display = 'block';
        }
        var navWrap = document.querySelector('.nav-avatar-wrap');
        if (navWrap && navWrap.parentNode) {
          var loginLink = document.createElement('a');
          loginLink.href = '/auth/login';
          loginLink.className = 'nav-cta';
          loginLink.id = 'nav-login-btn';
          loginLink.textContent = 'Login';
          navWrap.parentNode.replaceChild(loginLink, navWrap);
        }
      } catch(_) {
        showDeleteErr('Network error — please try again.');
        delConfirmBtn.disabled = false;
        delConfirmBtn.textContent = origLabel;
        if (delCancelBtn) delCancelBtn.disabled = false;
      }
    });
  }
})();
