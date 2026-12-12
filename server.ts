import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import express, { Request, Response, NextFunction } from 'express';
import compression from 'compression';
import cookieParser from 'cookie-parser';
import cors from 'cors';
import multer from 'multer';
import AdmZip from 'adm-zip';

import {
  MAX_INPUT_BYTES,
  FREE_MAX_BYTES,
  OWNER_ID,
  apiTokens,
  blacklist,
  createSession,
  dailyCount,
  deletePresetRecord,
  deleteSession,
  deleteUserData,
  effectiveLimit,
  ensureUserData,
  getPreset,
  getSession,
  incidents,
  isPremium,
  isVerified,
  keysDb,
  listPresets,
  maintenanceMode,
  onCooldown,
  presetLimit,
  recordUsage,
  savePresetRecord,
  stats,
  userData,
  verifiedUsers,
} from './src/state.js';
import { obfuscateSource, runDarklua } from './src/obfuscator.js';

const PORT = Number(process.env.PORT || '3000');
const ROOT_DIR = process.cwd();
const WEBSITE_DIR = path.join(ROOT_DIR, 'website');
const ASSETS_DIR = path.join(WEBSITE_DIR, 'assets');

const PRIVATE_PATH = process.env.API_PRIVATE_PATH || '/api/_/obf';
const PRIVATE_BATCH_PATH = `${PRIVATE_PATH}_batch`;

const DISCORD_CLIENT_ID = process.env.DISCORD_CLIENT_ID || '';
const DISCORD_CLIENT_SECRET = process.env.DISCORD_CLIENT_SECRET || '';
const DISCORD_REDIRECT_URI = process.env.DISCORD_REDIRECT_URI || '';
const OAUTH_CONFIGURED = Boolean(DISCORD_CLIENT_ID && DISCORD_CLIENT_SECRET && DISCORD_REDIRECT_URI);

const VALID_LEVELS = new Set([1, 3]);
const VALID_DL_MODES = new Set(['minify', 'rename', 'clean', 'shrink', 'full']);
const VALID_WEB_LAYERS = new Set(['rename', 'deadcode', 'flatten', 'fracture', 'junk', 'opaque', 'shuffle']);

const BATCH_MAX_ZIP_B = 8 * 1024 * 1024;
const BATCH_MAX_FILES = 20;

// ── IP-based bad-auth rate limiter ────────────────────────────────────────────
const BAD_AUTH_WINDOW_MS = 300_000;
const BAD_AUTH_LIMIT = 20;
const badAuthHits = new Map<string, number[]>();

function checkBadAuth(ip: string): boolean {
  const now = Date.now();
  const hits = (badAuthHits.get(ip) || []).filter((t) => now - t < BAD_AUTH_WINDOW_MS);
  badAuthHits.set(ip, hits);
  return hits.length >= BAD_AUTH_LIMIT;
}

function recordBadAuth(ip: string): void {
  const hits = badAuthHits.get(ip) || [];
  hits.push(Date.now());
  badAuthHits.set(ip, hits);
}

// ── Source-probing block ──────────────────────────────────────────────────────
const SOURCE_BLOCK = /(\.\.|%2e%2e|%2F%2e|%00|\/obfuscator|\/bot\.py|\/bin\/|\.sqlite|obfuscate\.lua|\/loader|\/vm\/|\/ast\/|\.git|\/proc\/|\/etc\/|\/src\/|\/server\.ts)/i;

const CSP = [
  "default-src 'self'",
  "style-src 'self' https://fonts.googleapis.com 'unsafe-inline'",
  "font-src https://fonts.gstatic.com",
  "script-src 'self'",
  "img-src 'self' data: https://cdn.discordapp.com",
  "connect-src 'self'",
  "base-uri 'self'",
  "form-action 'self'",
].join('; ') + ';';

const PAGE_PATHS = new Set([
  '/',
  '/obfuscate',
  '/faq',
  '/tos',
  '/privacy',
  '/changelog',
  '/account',
  '/api/docs',
  '/error',
  '/status',
]);

class HttpError extends Error {
  status: number;
  detail: string;
  constructor(status: number, detail: string) {
    super(detail);
    this.status = status;
    this.detail = detail;
  }
}

function wantsHtml(req: Request): boolean {
  const accept = req.headers.accept || '';
  return accept.includes('text/html') && !accept.includes('application/json');
}

function sendErrorHtml(res: Response, code: number, message = ''): void {
  const errorPath = path.join(WEBSITE_DIR, 'error.html');
  try {
    const html = fs.readFileSync(errorPath, 'utf-8');
    res.status(code).setHeader('X-Error-Code', String(code)).type('html').send(html);
  } catch {
    res.status(code).type('html').send(`<h1>${code}</h1><p>${message || 'Error'}</p>`);
  }
}

function cookieOptions(req: Request, maxAgeMs?: number) {
  const isHttps = req.secure || req.headers['x-forwarded-proto'] === 'https';
  return {
    httpOnly: true,
    sameSite: (isHttps ? 'none' : 'lax') as 'none' | 'lax',
    secure: isHttps,
    path: '/',
    ...(maxAgeMs !== undefined ? { maxAge: maxAgeMs } : {}),
  };
}

function getSessionUid(req: Request): { uid: number | null; sid: string | null } {
  const sid = req.cookies?.nmk_sid as string | undefined;
  if (!sid) return { uid: null, sid: null };
  const data = getSession(sid);
  if (!data) return { uid: null, sid: null };
  if (blacklist.has(data.uid)) return { uid: null, sid: null };
  return { uid: data.uid, sid };
}

function requireAuth(req: Request): number {
  const ip = req.ip || 'unknown';
  const { uid: sessionUid } = getSessionUid(req);
  if (sessionUid !== null) return sessionUid;

  const apiKey = req.header('X-API-Key');
  if (!apiKey) {
    recordBadAuth(ip);
    throw new HttpError(
      401,
      'Not logged in. Use Discord login on the website or provide an X-API-Key header.'
    );
  }
  const entry = apiTokens.get(apiKey);
  if (!entry) {
    recordBadAuth(ip);
    throw new HttpError(401, 'Invalid API key.');
  }
  const uid = Number(entry.uid);
  if (blacklist.has(uid)) {
    throw new HttpError(403, 'This account is blacklisted.');
  }
  return uid;
}

const app = express();
app.set('trust proxy', true);
app.disable('x-powered-by');

app.use(compression({ threshold: 1024 }));
app.use(cookieParser());
app.use(express.json({ limit: '256kb' }));

const allowedOrigins = (process.env.CORS_ORIGINS || '*').split(',');
app.use(
  cors({
    origin: allowedOrigins.includes('*') ? true : allowedOrigins,
    methods: ['GET', 'POST', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['X-API-Key', 'Content-Type', 'Accept', 'X-Requested-With'],
    exposedHeaders: ['X-Request-ID'],
    maxAge: 600,
  })
);

// Security + Maintenance middleware
app.use((req: Request, res: Response, next: NextFunction) => {
  const reqPath = req.path;
  const ip = req.ip || 'unknown';

  if (checkBadAuth(ip)) {
    res
      .status(429)
      .setHeader('Retry-After', String(BAD_AUTH_WINDOW_MS / 1000))
      .json({ detail: 'Too many failed requests. Try again later.' });
    return;
  }

  if (SOURCE_BLOCK.test(reqPath)) {
    res.status(403).type('text/plain').send('Forbidden');
    return;
  }

  if (maintenanceMode) {
    const isPage =
      PAGE_PATHS.has(reqPath) ||
      (!reqPath.startsWith('/api/') &&
        !reqPath.startsWith('/assets/') &&
        !reqPath.startsWith('/auth/'));
    if (isPage) {
      const accept = req.headers.accept || '';
      if (accept.includes('text/html') || !reqPath.startsWith('/api/')) {
        const maintPath = path.join(WEBSITE_DIR, 'maintenance.html');
        try {
          const html = fs.readFileSync(maintPath, 'utf-8');
          res.status(503).type('html').send(html);
          return;
        } catch {
          res.status(503).type('text/plain').send('Under maintenance. Try again shortly.');
          return;
        }
      }
    }
  }

  res.setHeader('X-Request-ID', crypto.randomUUID());
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-XSS-Protection', '0');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=(), interest-cohort=()');
  res.setHeader('Content-Security-Policy', CSP);
  res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
  res.setHeader('X-Powered-By', 'Kiri');

  if (reqPath.startsWith('/assets/')) {
    res.setHeader('Cache-Control', 'public, max-age=86400, stale-while-revalidate=3600');
  } else if (
    ['/', '/obfuscate', '/faq', '/tos', '/privacy', '/api/docs', '/status'].includes(reqPath)
  ) {
    res.setHeader('Cache-Control', 'no-cache, must-revalidate');
  } else if (reqPath === '/api/stats' || reqPath === '/api/status') {
    res.setHeader('Cache-Control', 'public, max-age=30, stale-while-revalidate=10');
  }

  next();
});

// ── Public & Health API routes ────────────────────────────────────────────────

app.get('/api/health', (_req, res) => {
  res.sendFile(path.join(WEBSITE_DIR, 'health.html'));
});

app.get('/api/stats', (_req, res) => {
  res.json({
    obfuscated: stats.obfuscated,
    failed: stats.failed,
    total: stats.obfuscated + stats.failed,
  });
});

app.get('/api/health/status', (_req, res) => {
  res.json({
    status: 'ok',
    service: 'Kiri API',
    version: '2.0.0',
    maintenance: maintenanceMode,
  });
});

app.get('/api/status', (_req, res) => {
  const active = incidents.filter((i) => i.status !== 'resolved');
  let overall = 'operational';
  if (maintenanceMode) {
    overall = 'maintenance';
  } else if (active.some((i) => i.severity === 'critical')) {
    overall = 'outage';
  } else if (active.length > 0) {
    overall = 'degraded';
  }

  const svcStatus = maintenanceMode ? 'maintenance' : 'operational';
  const botStatus = maintenanceMode ? 'maintenance' : 'unknown';

  res.json({
    overall,
    maintenance: maintenanceMode,
    services: {
      website: { name: 'Website', status: svcStatus, latency_ms: null },
      api: { name: 'API', status: svcStatus, latency_ms: null },
      bot: { name: 'Discord Bot', status: botStatus, latency_ms: null },
    },
    incidents,
    checked_at: Date.now() / 1000,
  });
});

// ── Website page routes ───────────────────────────────────────────────────────

function sendPage(name: string, res: Response, next: NextFunction): void {
  const pagePath = path.join(WEBSITE_DIR, name);
  if (!fs.existsSync(pagePath)) {
    next(new HttpError(404, 'Page not found.'));
    return;
  }
  res.type('html').sendFile(pagePath);
}

app.get('/', (_req, res, next) => sendPage('index.html', res, next));
app.get('/faq', (_req, res, next) => sendPage('faq.html', res, next));
app.get('/tos', (_req, res, next) => sendPage('tos.html', res, next));
app.get('/privacy', (_req, res, next) => sendPage('privacy.html', res, next));
app.get('/changelog', (_req, res, next) => sendPage('changelog.html', res, next));
app.get('/api/docs', (_req, res, next) => sendPage('docs.html', res, next));
app.get('/account', (_req, res, next) => sendPage('account.html', res, next));
app.get('/error', (_req, res, next) => sendPage('error.html', res, next));
app.get('/status', (_req, res, next) => sendPage('status.html', res, next));

app.get('/favicon.ico', (_req, res) => {
  const ico = path.join(WEBSITE_DIR, 'favicon.ico');
  if (fs.existsSync(ico)) {
    res.sendFile(ico);
  } else {
    res.status(204).end();
  }
});

app.get('/obfuscate', (_req, res, next) => {
  const obfPath = path.join(WEBSITE_DIR, 'obfuscate.html');
  try {
    let html = fs.readFileSync(obfPath, 'utf-8');
    const injection =
      `<meta name="x-ep" content="${PRIVATE_PATH}" />\n` +
      `  <meta name="x-batch-ep" content="${PRIVATE_BATCH_PATH}" />`;
    html = html.replace('</head>', `  ${injection}\n</head>`);
    res.type('html').send(html);
  } catch {
    next(new HttpError(404, 'Page not found.'));
  }
});

// ── Auth / Discord OAuth routes ───────────────────────────────────────────────

app.get('/auth/login', (req, res) => {
  if (!OAUTH_CONFIGURED) {
    // Standalone web preview fallback when Discord OAuth env vars are not configured
    const sid = createSession(OWNER_ID, 'Kiri Demo', '');
    res.cookie('nmk_sid', sid, cookieOptions(req, 7 * 24 * 3600 * 1000));
    res.redirect('/obfuscate');
    return;
  }

  const state = crypto.randomBytes(16).toString('hex');
  const params = new URLSearchParams({
    client_id: DISCORD_CLIENT_ID,
    redirect_uri: DISCORD_REDIRECT_URI,
    response_type: 'code',
    scope: 'identify',
    state,
    prompt: 'none',
  });
  res.cookie('nmk_oauth_state', state, cookieOptions(req, 300 * 1000));
  res.redirect(`https://discord.com/api/oauth2/authorize?${params.toString()}`);
});

app.get('/auth/callback', async (req, res) => {
  const error = req.query.error as string | undefined;
  const code = req.query.code as string | undefined;
  const state = req.query.state as string | undefined;

  if (error) {
    res.redirect(`/obfuscate?auth_error=${encodeURIComponent(error || 'access_denied')}`);
    return;
  }

  if (!OAUTH_CONFIGURED) {
    res.status(503).json({ detail: 'Discord OAuth not configured.' });
    return;
  }

  const storedState = req.cookies?.nmk_oauth_state as string | undefined;
  if (!storedState || storedState !== state) {
    res.redirect('/obfuscate?auth_error=invalid_state');
    return;
  }

  if (!code) {
    res.redirect('/obfuscate?auth_error=missing_code');
    return;
  }

  try {
    const tokenResp = await fetch('https://discord.com/api/oauth2/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        client_id: DISCORD_CLIENT_ID,
        client_secret: DISCORD_CLIENT_SECRET,
        grant_type: 'authorization_code',
        code,
        redirect_uri: DISCORD_REDIRECT_URI,
      }),
    });

    if (!tokenResp.ok) {
      res.redirect('/obfuscate?auth_error=token_exchange_failed');
      return;
    }

    const tokenData = (await tokenResp.json()) as { access_token?: string };
    if (!tokenData.access_token) {
      res.redirect('/obfuscate?auth_error=no_access_token');
      return;
    }

    const userResp = await fetch('https://discord.com/api/users/@me', {
      headers: { Authorization: `Bearer ${tokenData.access_token}` },
    });
    if (!userResp.ok) {
      res.redirect('/obfuscate?auth_error=user_fetch_failed');
      return;
    }

    const discordUser = (await userResp.json()) as {
      id: string;
      global_name?: string;
      username?: string;
      avatar?: string;
    };

    const uid = Number(discordUser.id);
    const username = discordUser.global_name || discordUser.username || '';
    const avatar = discordUser.avatar || '';

    if (blacklist.has(uid)) {
      res.redirect('/obfuscate?auth_error=blacklisted');
      return;
    }

    verifiedUsers.add(uid);
    const sid = createSession(uid, username, avatar);
    res.clearCookie('nmk_oauth_state', { path: '/' });
    res.cookie('nmk_sid', sid, cookieOptions(req, 7 * 24 * 3600 * 1000));
    res.redirect('/obfuscate');
  } catch {
    res.redirect('/obfuscate?auth_error=internal');
  }
});

app.get('/auth/logout', (req, res) => {
  const sid = req.cookies?.nmk_sid as string | undefined;
  if (sid) deleteSession(sid);
  res.clearCookie('nmk_sid', cookieOptions(req));
  res.redirect('/obfuscate');
});

app.get('/api/me', (req, res) => {
  const sid = req.cookies?.nmk_sid as string | undefined;
  const sessionInfo = sid ? getSession(sid) : null;

  let uid: number;
  if (sessionInfo && !blacklist.has(sessionInfo.uid)) {
    uid = sessionInfo.uid;
  } else {
    uid = requireAuth(req);
  }

  const premium = isPremium(uid);
  const used = dailyCount(uid);
  const limit = effectiveLimit(uid);
  const cd = onCooldown(uid);

  const ud = userData.get(uid);
  const premUntil = ud?.premium_until || 0;

  const result: Record<string, unknown> = {
    uid,
    premium,
    premium_until: premUntil > Date.now() / 1000 ? premUntil : null,
    daily_used: used,
    daily_limit: limit >= 10 ** 8 ? null : limit,
    cooldown_remaining: Math.round(cd * 10) / 10,
    auth_method: sessionInfo ? 'discord' : 'api_key',
    verified: isVerified(uid),
  };

  if (sessionInfo) {
    const avatar = sessionInfo.avatar || '';
    result.username = sessionInfo.username || '';
    result.avatar_url = avatar
      ? `https://cdn.discordapp.com/avatars/${uid}/${avatar}.png?size=64`
      : `https://cdn.discordapp.com/embed/avatars/${uid % 5}.png`;
  }

  res.json(result);
});

function requireCsrfForCookieMutation(req: Request): void {
  if (req.header('X-API-Key')) return;
  if (req.header('X-Requested-With')) return;
  const origin = (req.header('origin') || '').trim();
  if (origin) {
    try {
      const originHost = new URL(origin).host.toLowerCase();
      const fwdHost = String(req.headers['x-forwarded-host'] || '')
        .split(',')[0]
        .trim()
        .toLowerCase();
      const host = String(req.headers.host || '').toLowerCase();
      if (originHost && (originHost === fwdHost || originHost === host)) {
        return;
      }
    } catch {
      // fall through to 403
    }
  }
  throw new HttpError(403, 'Cross-origin request rejected.');
}

function handleDeleteOwnAccount(req: Request, res: Response, next: NextFunction): void {
  try {
    const uid = requireAuth(req);
    requireCsrfForCookieMutation(req);
    const deleted = deleteUserData(uid, false);
    res.clearCookie('nmk_sid', cookieOptions(req));
    res.json({
      ok: true,
      uid,
      deleted,
      message: 'Your stored account data has been permanently deleted.',
    });
  } catch (err) {
    next(err);
  }
}

app.delete('/api/me', handleDeleteOwnAccount);
app.post('/api/account/delete', handleDeleteOwnAccount);

app.post('/api/admin/delete-user', (req, res, next) => {
  try {
    const callerUid = requireAuth(req);
    requireCsrfForCookieMutation(req);
    if (callerUid !== OWNER_ID) {
      throw new HttpError(403, 'Owner only.');
    }
    const body = (req.body && typeof req.body === 'object' ? req.body : {}) as Record<string, unknown>;
    const rawUid = String(body.uid ?? body.user_id ?? '').trim();
    if (!/^\d+$/.test(rawUid)) {
      throw new HttpError(400, 'Provide a valid numeric user ID.');
    }
    const targetUid = Number(rawUid);
    if (!Number.isSafeInteger(targetUid) || targetUid <= 0) {
      throw new HttpError(400, 'Provide a valid positive numeric user ID.');
    }
    if (targetUid === OWNER_ID) {
      throw new HttpError(400, 'Cannot delete the service owner account.');
    }
    const deleted = deleteUserData(targetUid, true);
    res.json({
      ok: true,
      uid: targetUid,
      deleted,
      message: `All stored records for user ${targetUid} have been deleted.`,
    });
  } catch (err) {
    next(err);
  }
});

// ── Presets & Key Redemption endpoints ────────────────────────────────────────

function normalizePresetLayers(raw: unknown): string[] {
  if (raw === undefined || raw === null) return [];
  let parts: string[];
  if (Array.isArray(raw)) {
    parts = raw.map((p) => String(p).trim().toLowerCase()).filter(Boolean);
  } else if (typeof raw === 'string') {
    parts = raw.split(',').map((p) => p.trim().toLowerCase()).filter(Boolean);
  } else {
    throw new HttpError(400, 'Invalid disabled_layers format.');
  }
  const bad = parts.filter((p) => !VALID_WEB_LAYERS.has(p));
  if (bad.length > 0) {
    throw new HttpError(
      400,
      `Unknown layer(s): ${bad.join(', ')}. Valid: ${Array.from(VALID_WEB_LAYERS).sort().join(', ')}.`
    );
  }
  return Array.from(new Set(parts));
}

app.get('/api/presets', (req, res, next) => {
  try {
    const uid = requireAuth(req);
    const rows = listPresets(uid);
    res.json({
      presets: rows,
      count: rows.length,
      limit: presetLimit(uid),
      premium: isPremium(uid),
    });
  } catch (err) {
    next(err);
  }
});

app.post('/api/presets', (req, res, next) => {
  try {
    const uid = requireAuth(req);
    const body = (req.body && typeof req.body === 'object' ? req.body : {}) as Record<string, unknown>;
    const name = String(body.name ?? '').trim().slice(0, 32);
    if (!name) {
      throw new HttpError(400, 'Preset name cannot be empty.');
    }

    const rawLevel = String(body.level ?? 'basic').trim().toLowerCase();
    let levelStr: 'basic' | 'ultra';
    if (rawLevel === '3' || rawLevel === 'ultra') {
      levelStr = 'ultra';
    } else if (rawLevel === '1' || rawLevel === 'basic') {
      levelStr = 'basic';
    } else {
      throw new HttpError(400, 'Invalid level. Use basic (1) or ultra (3).');
    }

    const premium = isPremium(uid);
    if (levelStr === 'ultra' && !premium) {
      throw new HttpError(403, 'Level 3 (Ultra) is a premium feature.');
    }

    const rawLayers = body.disabled_layers !== undefined ? body.disabled_layers : body.layers;
    const disabledLayers = normalizePresetLayers(rawLayers);

    const existing = getPreset(uid, name);
    const limit = presetLimit(uid);
    if (!existing && listPresets(uid).length >= limit) {
      const hint = premium ? '' : ' Upgrade to Premium for up to 10 presets.';
      throw new HttpError(403, `Preset limit reached (${limit}/${limit}).${hint}`);
    }

    const expiration = body.expiration !== undefined ? Boolean(body.expiration) : (existing ? existing.expiration : true);
    let preserveName = existing ? existing.preserve_name : false;
    if (body.preserve_name !== undefined) {
      preserveName = Boolean(body.preserve_name);
      if (preserveName && !premium) {
        throw new HttpError(403, 'Preserve filename is a premium feature.');
      }
    }

    const saved = savePresetRecord(uid, name, levelStr, expiration, preserveName, disabledLayers);
    const rows = listPresets(uid);
    res.json({
      ok: true,
      updated: Boolean(existing),
      preset: saved,
      presets: rows,
      count: rows.length,
      limit,
      premium,
    });
  } catch (err) {
    next(err);
  }
});

app.post('/api/presets/delete', (req, res, next) => {
  try {
    const uid = requireAuth(req);
    const body = (req.body && typeof req.body === 'object' ? req.body : {}) as Record<string, unknown>;
    const name = String(body.name ?? '').trim();
    if (!name) {
      throw new HttpError(400, 'Preset name is required.');
    }
    if (!deletePresetRecord(uid, name)) {
      throw new HttpError(404, `No preset named '${name}'.`);
    }
    const rows = listPresets(uid);
    res.json({
      ok: true,
      deleted: name,
      presets: rows,
      count: rows.length,
      limit: presetLimit(uid),
      premium: isPremium(uid),
    });
  } catch (err) {
    next(err);
  }
});

app.post('/api/redeem', (req, res, next) => {
  try {
    const uid = requireAuth(req);
    const body = (req.body && typeof req.body === 'object' ? req.body : {}) as Record<string, unknown>;
    const key = String(body.key ?? '').toUpperCase().trim();
    if (!key) {
      throw new HttpError(400, 'Please enter a premium key.');
    }
    const rec = keysDb.get(key);
    if (!rec) {
      throw new HttpError(404, 'That key does not exist.');
    }
    const now = Date.now() / 1000;
    if (rec.expires && now > rec.expires) {
      throw new HttpError(400, 'That key has expired.');
    }
    const maxUses = rec.max_uses || 1;
    const useCount = rec.use_count || 0;
    if (maxUses === 1 && rec.redeemed_by && rec.redeemed_by === uid) {
      throw new HttpError(400, 'You have already redeemed this key.');
    }
    if (maxUses === 1 && rec.redeemed_by) {
      throw new HttpError(400, 'That key has already been used.');
    }
    if (maxUses > 1 && useCount >= maxUses) {
      throw new HttpError(400, `This key has reached its maximum uses (${maxUses}).`);
    }

    const durationDays = rec.duration_days || 30;
    const premiumUntil = now + durationDays * 86400;
    const ud = ensureUserData(uid);
    ud.premium_until = premiumUntil;
    ud.cooldown_until = 0;

    rec.use_count = useCount + 1;
    if (maxUses === 1) {
      rec.redeemed_by = uid;
    }

    res.json({
      ok: true,
      duration_days: durationDays,
      premium_until: premiumUntil,
      message: `Premium activated for ${durationDays} day${durationDays === 1 ? '' : 's'}!`,
    });
  } catch (err) {
    next(err);
  }
});

// ── Obfuscation endpoints ─────────────────────────────────────────────────────

const uploadSingle = multer({
  storage: multer.memoryStorage(),
  limits: {
    fileSize: MAX_INPUT_BYTES + 1024 * 64,
    fieldSize: MAX_INPUT_BYTES + 1024 * 64,
  },
});

const uploadBatch = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: BATCH_MAX_ZIP_B + 1024 * 64 },
});

function parseDisabledLayers(raw?: string): string {
  if (!raw) return '';
  const parts = raw
    .split(',')
    .map((p) => p.trim().toLowerCase())
    .filter(Boolean);
  const bad = parts.filter((p) => !VALID_WEB_LAYERS.has(p));
  if (bad.length > 0) {
    throw new HttpError(
      400,
      `Unknown layer(s): ${bad.join(', ')}. Valid: ${Array.from(VALID_WEB_LAYERS).sort().join(', ')}.`
    );
  }
  return parts.join(',');
}

app.post(PRIVATE_PATH, uploadSingle.single('file'), async (req, res, next) => {
  try {
    const uid = requireAuth(req);

    if (uid !== OWNER_ID && !isVerified(uid)) {
      throw new HttpError(
        403,
        'Account not verified. Run /verify in the Discord server to activate your account.'
      );
    }

    if (maintenanceMode) {
      throw new HttpError(503, 'The obfuscator is under maintenance. Try again later.');
    }

    const premium = isPremium(uid);

    if (!premium) {
      const used = dailyCount(uid);
      const limit = effectiveLimit(uid);
      if (used >= limit) {
        throw new HttpError(
          429,
          `Daily limit reached (${limit} obfuscations). Resets at midnight UTC.`
        );
      }
      const cd = onCooldown(uid);
      if (cd > 0) {
        throw new HttpError(429, `Cooldown active. Try again in ${Math.floor(cd)}s.`);
      }
    }

    const level = Number(req.body?.level ?? 1);
    if (!VALID_LEVELS.has(level)) {
      throw new HttpError(400, 'Invalid level. Use 1 (Basic) or 3 (Ultra — premium only).');
    }
    if (level === 3 && !premium) {
      throw new HttpError(403, 'Level 3 (Ultra) is a premium feature.');
    }

    const darkluaMode = (req.body?.darklua_mode as string | undefined) || '';
    if (darkluaMode && !VALID_DL_MODES.has(darkluaMode)) {
      throw new HttpError(
        400,
        `Invalid darklua_mode. Choose from: ${Array.from(VALID_DL_MODES).sort().join(', ')}.`
      );
    }

    const disabledLayers = parseDisabledLayers(req.body?.disabled_layers as string | undefined);

    const sizeLimit = premium ? MAX_INPUT_BYTES : FREE_MAX_BYTES;
    const sizeLabel = premium ? '2 MB' : '100 KB (2 MB for Premium)';

    let rawBuf: Buffer;
    let fname: string;

    if (req.file) {
      const ext = (req.file.originalname || '').split('.').pop()?.toLowerCase() || '';
      if (ext !== 'lua' && ext !== 'txt') {
        throw new HttpError(400, 'Only .lua or .txt files are accepted.');
      }
      rawBuf = req.file.buffer;
      fname = req.file.originalname || 'script.lua';
    } else if (typeof req.body?.code === 'string' && req.body.code.length > 0) {
      rawBuf = Buffer.from(req.body.code, 'utf-8');
      fname = 'code_block.lua';
    } else {
      throw new HttpError(400, 'Provide either a file upload or a code field.');
    }

    if (rawBuf.length > sizeLimit) {
      throw new HttpError(413, `Input too large. Maximum is ${sizeLabel}.`);
    }

    let sourceCode = rawBuf.toString('utf-8');

    if (darkluaMode) {
      if (!premium) {
        throw new HttpError(403, 'darklua pre-processing is a premium feature.');
      }
      const dlRes = await runDarklua(sourceCode, darkluaMode);
      if (!dlRes.ok || !dlRes.output) {
        throw new HttpError(422, `darklua failed: ${dlRes.info}`);
      }
      sourceCode = dlRes.output;
    }

    const obfRes = await obfuscateSource(sourceCode, level, disabledLayers);
    if (!obfRes.ok || !obfRes.output) {
      stats.failed += 1;
      throw new HttpError(422, `Obfuscation failed: ${obfRes.info}`);
    }

    stats.obfuscated += 1;
    recordUsage(uid, premium);

    const safeFname = fname.replace(/[^A-Za-z0-9_.\-]/g, '_');
    const outBytes = Buffer.byteLength(obfRes.output, 'utf-8');

    res.json({
      filename: `obfuscated-${safeFname}`,
      output: obfRes.output,
      size: outBytes,
    });
  } catch (err) {
    next(err);
  }
});

app.post(PRIVATE_BATCH_PATH, uploadBatch.single('file'), async (req, res, next) => {
  try {
    const uid = requireAuth(req);

    if (uid !== OWNER_ID && !isVerified(uid)) {
      throw new HttpError(403, 'Account not verified. Run /verify in the Discord server.');
    }
    if (maintenanceMode) {
      throw new HttpError(503, 'The obfuscator is under maintenance.');
    }

    const premium = isPremium(uid);
    if (!premium && uid !== OWNER_ID) {
      throw new HttpError(403, 'Batch obfuscation is a Premium feature. Upgrade to use it.');
    }

    const level = Number(req.body?.level ?? 1);
    if (!VALID_LEVELS.has(level)) {
      throw new HttpError(400, 'Invalid level. Use 1 or 3.');
    }
    if (level === 3 && !premium) {
      throw new HttpError(403, 'Level 3 (Ultra) is a premium feature.');
    }

    const darkluaMode = (req.body?.darklua_mode as string | undefined) || '';
    if (darkluaMode && !VALID_DL_MODES.has(darkluaMode)) {
      throw new HttpError(400, 'Invalid darklua_mode.');
    }

    const disabledLayers = parseDisabledLayers(req.body?.disabled_layers as string | undefined);

    if (!req.file || !(req.file.originalname || '').toLowerCase().endsWith('.zip')) {
      throw new HttpError(400, 'Upload a .zip file.');
    }
    if (req.file.buffer.length > BATCH_MAX_ZIP_B) {
      throw new HttpError(413, `Zip too large. Maximum is ${BATCH_MAX_ZIP_B / (1024 * 1024)} MB.`);
    }

    let zf: AdmZip;
    try {
      zf = new AdmZip(req.file.buffer);
    } catch {
      throw new HttpError(400, 'Invalid zip archive — could not open file.');
    }

    const entries = zf
      .getEntries()
      .filter((e) => !e.isDirectory && /\.(lua|txt)$/i.test(e.entryName));

    if (entries.length === 0) {
      throw new HttpError(400, 'No .lua or .txt files found in the zip.');
    }
    if (entries.length > BATCH_MAX_FILES) {
      throw new HttpError(
        400,
        `Too many files (${entries.length}). Maximum is ${BATCH_MAX_FILES} per batch.`
      );
    }

    const outZip = new AdmZip();
    let okCount = 0;
    const failures: Array<{ name: string; reason: string }> = [];

    for (const entry of entries) {
      const shortName = path.basename(entry.entryName) || entry.entryName;
      let srcBuf: Buffer;
      try {
        srcBuf = entry.getData();
      } catch (err) {
        failures.push({ name: shortName, reason: `Read error: ${String(err)}` });
        continue;
      }

      if (srcBuf.length > MAX_INPUT_BYTES) {
        failures.push({
          name: shortName,
          reason: `File too large (${Math.floor(srcBuf.length / 1024)} KB, max 2 MB)`,
        });
        continue;
      }

      let code = srcBuf.toString('utf-8');
      if (darkluaMode) {
        const dlRes = await runDarklua(code, darkluaMode);
        if (!dlRes.ok || !dlRes.output) {
          failures.push({ name: shortName, reason: `darklua failed: ${dlRes.info}` });
          continue;
        }
        code = dlRes.output;
      }

      const obfRes = await obfuscateSource(code, level, disabledLayers);
      if (obfRes.ok && obfRes.output) {
        outZip.addFile(`obf_${shortName}`, Buffer.from(obfRes.output, 'utf-8'));
        okCount += 1;
      } else {
        const rawReason = obfRes.info.replace(/^Obfuscation failed:\s*/, '');
        const firstLine =
          rawReason
            .split('\n')
            .map((l) => l.trim())
            .find((l) => l.length > 0 && !l.startsWith('```')) || 'Unknown error';
        failures.push({ name: shortName, reason: firstLine.slice(0, 300) });
      }
    }

    if (okCount === 0) {
      throw new HttpError(
        422,
        'All files failed to obfuscate. Check that the scripts are valid Lua.'
      );
    }

    stats.obfuscated += 1;
    recordUsage(uid, premium);

    res.json({
      ok: okCount,
      failed_count: failures.length,
      total: entries.length,
      failures,
      filename: 'kiri-batch.zip',
      zip: outZip.toBuffer().toString('base64'),
    });
  } catch (err) {
    next(err);
  }
});

// Public API catch-all for /api/_/*
app.all('/api/_/*rest', (req, res) => {
  if (wantsHtml(req)) {
    sendErrorHtml(res, 404, 'This API endpoint does not exist or belongs to a different user.');
    return;
  }
  res.status(404).json({
    error: 'not_found',
    message: 'This API endpoint does not exist or belongs to a different user.',
    status: 404,
    docs: '/api/docs',
  });
});

// Static assets mounted AFTER route definitions (matching api.py)
if (fs.existsSync(ASSETS_DIR)) {
  app.use('/assets', express.static(ASSETS_DIR));
}

// 404 handler
app.use((req: Request, res: Response) => {
  if (wantsHtml(req)) {
    sendErrorHtml(res, 404);
    return;
  }
  res.status(404).json({ detail: 'Not found.' });
});

// Error handler
app.use((err: unknown, req: Request, res: Response, _next: NextFunction) => {
  if (err instanceof multer.MulterError && err.code === 'LIMIT_FILE_SIZE') {
    if (wantsHtml(req)) {
      sendErrorHtml(res, 413, 'Uploaded file exceeds maximum allowed size.');
      return;
    }
    res.status(413).json({ detail: 'Input too large.' });
    return;
  }

  if (err instanceof HttpError) {
    if (wantsHtml(req)) {
      sendErrorHtml(res, err.status, err.detail);
      return;
    }
    res.status(err.status).json({ detail: err.detail });
    return;
  }

  const msg = err instanceof Error ? err.message : 'Internal server error.';
  if (wantsHtml(req)) {
    sendErrorHtml(res, 500, msg);
    return;
  }
  res.status(500).json({ detail: `Internal error: ${msg}` });
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`[KIRI] Server listening on http://0.0.0.0:${PORT}`);
});
