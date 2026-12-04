/* Kiri — status page logic */
(function () {
  'use strict';

  /* ── State ── */
  var pastOpen = false;   // preserve past-incidents toggle across auto-refreshes

  /* ── DOM refs ── */
  var banner      = document.getElementById('overall-banner');
  var bannerIcon  = document.getElementById('overall-icon');
  var bannerText  = document.getElementById('overall-text');
  var bannerSub   = document.getElementById('overall-sub');
  var bannerBadge = document.getElementById('overall-badge');
  var lastChecked = document.getElementById('last-checked');
  var activeBadge = document.getElementById('active-badge');
  var activeWrap  = document.getElementById('active-incidents-wrap');
  var pastWrap    = document.getElementById('past-incidents-wrap');

  /* ── Helpers ── */
  function cap(s) { return s ? s.charAt(0).toUpperCase() + s.slice(1) : s; }

  function timeAgo(ts) {
    var diff = Math.floor(Date.now() / 1000 - ts);
    if (diff < 60)    return diff + 's ago';
    if (diff < 3600)  return Math.floor(diff / 60) + 'm ago';
    if (diff < 86400) return Math.floor(diff / 3600) + 'h ago';
    return Math.floor(diff / 86400) + 'd ago';
  }

  function fmtDate(ts) {
    return new Date(ts * 1000).toLocaleDateString(undefined, {
      month: 'short', day: 'numeric', year: 'numeric',
      hour: '2-digit', minute: '2-digit',
    });
  }

  function latencyClass(ms) {
    if (ms == null) return '';
    if (ms < 150) return 'good';
    if (ms < 500) return 'ok';
    return 'slow';
  }

  function setSvcCard(id, status, latencyMs) {
    var dot   = document.getElementById('dot-' + id);
    var stEl  = document.getElementById('svc-' + id + '-status');
    var latEl = document.getElementById('svc-' + id + '-latency');
    var labels = {
      operational: 'Operational', degraded: 'Degraded',
      outage: 'Outage', maintenance: 'Maintenance', unknown: 'Unknown',
    };
    if (dot)   dot.className    = 'svc-dot ' + (status || 'unknown');
    if (stEl)  stEl.textContent = labels[status] || cap(status) || '—';
    if (latEl) {
      latEl.textContent = latencyMs != null ? latencyMs + ' ms' : '—';
      latEl.className   = 'service-latency ' + latencyClass(latencyMs);
    }
  }

  function _esc(s) {
    return String(s)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;')
      .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  function severityBar(sev) {
    return '<div class="incident-bar ' + (sev || 'info') + '"></div>';
  }

  function statusBadgeHtml(status) {
    return '<span class="incident-status-badge badge-' + (status || 'investigating') + '">'
      + cap(status || 'Investigating') + '</span>';
  }

  function incidentHtml(inc) {
    return '<div class="incident-card">'
      + severityBar(inc.severity)
      + '<div class="incident-body">'
      + '<div class="incident-top">'
      + '<div class="incident-title">' + _esc(inc.title) + '</div>'
      + statusBadgeHtml(inc.status)
      + '</div>'
      + '<div class="incident-desc">' + _esc(inc.body || '') + '</div>'
      + '<div class="incident-meta">'
      + '<span style="font-family:\'JetBrains Mono\',monospace;opacity:.6">#' + inc.id + '</span>  ·  '
      + 'Posted ' + fmtDate(inc.created_at)
      + (inc.updated_at > inc.created_at ? '  ·  Updated ' + timeAgo(inc.updated_at) : '')
      + (inc.resolved_at ? '  ·  Resolved ' + timeAgo(inc.resolved_at) : '')
      + '</div>'
      + '</div></div>';
  }


  /* ── Fetch & render ── */
  async function fetchStatus() {
    var t0 = performance.now();
    try {
      var r          = await fetch('/api/status');
      var apiLatency = Math.round(performance.now() - t0);
      if (!r.ok) throw new Error('HTTP ' + r.status);
      var d = await r.json();

      /* Overall banner */
      var overall = d.overall || 'unknown';
      var cfg = {
        operational: { icon: '✓', text: 'All Systems Operational',
                       sub: 'Everything is running normally.', badge: 'Operational' },
        degraded:    { icon: '⚠', text: 'Degraded Performance',
                       sub: 'Some services are experiencing issues.', badge: 'Degraded' },
        outage:      { icon: '✕', text: 'Service Outage',
                       sub: 'We are actively working on a fix.', badge: 'Outage' },
        maintenance: { icon: '⚙', text: 'Under Maintenance',
                       sub: 'Services are temporarily offline for maintenance.', badge: 'Maintenance' },
      }[overall] || { icon: '?', text: 'Status Unknown', sub: '', badge: 'Unknown' };

      banner.className        = 'overall-banner ' + overall;
      bannerIcon.textContent  = cfg.icon;
      bannerText.textContent  = cfg.text;
      bannerSub.textContent   = cfg.sub;
      bannerBadge.textContent = cfg.badge;

      /* Services */
      var svcs = d.services || {};
      setSvcCard('website', (svcs.website || {}).status, apiLatency);
      setSvcCard('api',     (svcs.api     || {}).status, apiLatency);
      setSvcCard('bot',     (svcs.bot     || {}).status, (svcs.bot || {}).latency_ms);

      /* Incidents */
      var incidents = d.incidents || [];
      var active    = incidents.filter(function (i) { return i.status !== 'resolved'; });
      var past      = incidents.filter(function (i) { return i.status === 'resolved'; });

      if (active.length) {
        activeBadge.textContent = active.length;
        activeBadge.className   = 'section-hdr-badge visible';
        activeWrap.innerHTML    = '<div class="incident-list">' + active.map(incidentHtml).join('') + '</div>';
      } else {
        activeBadge.className = 'section-hdr-badge';
        activeWrap.innerHTML  = '<div class="no-incidents"><div class="no-incidents-icon">✓</div>No active incidents</div>';
      }

      if (past.length) {
        var count = past.length;
        var openLabel = pastOpen ? 'Hide' : 'Show';
        pastWrap.innerHTML =
          '<button class="past-toggle' + (pastOpen ? ' open' : '') + '" id="past-toggle">'
          + '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>'
          + openLabel + ' ' + count + ' resolved incident' + (count !== 1 ? 's' : '') + '</button>'
          + '<div id="past-list"' + (pastOpen ? ' class="past-list-open"' : '') + '>'
          + past.map(incidentHtml).join('') + '</div>';
        document.getElementById('past-toggle').addEventListener('click', function () {
          var list = document.getElementById('past-list');
          if (!list) return;
          pastOpen = !pastOpen;
          list.className      = pastOpen ? 'past-list-open' : '';
          this.className      = 'past-toggle' + (pastOpen ? ' open' : '');
          var label = (pastOpen ? 'Hide' : 'Show') + ' ' + count
            + ' resolved incident' + (count !== 1 ? 's' : '');
          this.lastChild.textContent = label;
        });
      } else {
        pastWrap.innerHTML = '<div class="no-incidents" style="font-size:.85rem;padding:1.5rem;">No incident history yet</div>';
      }

      lastChecked.textContent = 'Last checked ' + new Date().toLocaleTimeString();

    } catch (e) {
      banner.className        = 'overall-banner';
      bannerIcon.textContent  = '?';
      bannerText.textContent  = 'Unable to Reach Status API';
      bannerSub.textContent   = 'Could not connect — check your internet connection.';
      bannerBadge.textContent = 'Unknown';
      lastChecked.textContent = 'Failed at ' + new Date().toLocaleTimeString();
    }
  }

  fetchStatus();
  setInterval(fetchStatus, 30000);
})();
