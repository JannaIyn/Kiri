(async function() {
  var loading = document.getElementById('acct-loading');
  var content = document.getElementById('acct-content');
  var loggedOut = document.getElementById('acct-logged-out');

  var res, data;
  try {
    res = await fetch('/api/me', { credentials: 'same-origin' });
    data = res.ok ? await res.json() : null;
  } catch(_) { data = null; }

  loading.style.display = 'none';

  if (!data || !data.username) {
    loggedOut.style.display = '';
    return;
  }

  content.style.display = '';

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
  var progressFill = document.getElementById('acct-progress-fill');
  if (limit === null || limit === undefined) {
    limitSub.textContent = 'Unlimited';
    progressFill.style.width = '0%';
    document.getElementById('acct-progress-wrap').style.display = 'none';
  } else {
    limitSub.textContent = 'of ' + limit + ' daily';
    var pct = Math.min(100, Math.round((used / limit) * 100));
    progressFill.style.width = pct + '%';
    if (pct >= 100) progressFill.style.background = '#f87171';
    else if (pct >= 80) progressFill.style.background = '#fbbf24';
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
    cdSub.textContent = 'Until next obfuscation';
  }
})();
