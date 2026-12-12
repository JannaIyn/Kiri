import crypto from 'node:crypto';

export const BASE_DAILY_LIMIT = 3;
export const COOLDOWN_SECS = 300;
export const MAX_INPUT_BYTES = 2 * 1024 * 1024; // 2 MB — premium
export const FREE_MAX_BYTES = 100 * 1024; // 100 KB — free
export const OWNER_ID = Number(process.env.OWNER_ID || '1105785810789347399');

export interface UserData {
  uid: number;
  count: number;
  date: string;
  cooldown_until: number;
  bonus: number;
  premium_until: number;
  gift_cooldown_until: number;
  verified: number;
}

export interface SessionData {
  session_id: string;
  uid: number;
  username: string;
  avatar: string;
  created_at: number;
  expires_at: number;
}

export interface ApiTokenEntry {
  uid: number;
  created_at: string;
}

export interface Incident {
  id: number;
  title: string;
  body: string;
  severity: 'info' | 'warning' | 'critical';
  status: 'investigating' | 'identified' | 'monitoring' | 'resolved';
  created_at: number;
  updated_at: number;
  resolved_at: number | null;
}

export interface PresetRecord {
  name: string;
  level: 'basic' | 'ultra';
  expiration: boolean;
  preserve_name: boolean;
  disabled_layers: string[];
  layers: string;
  created_at: string;
}

export interface KeyRecord {
  key: string;
  duration_days: number;
  issued_by: number;
  issued_at: string;
  expires: number;
  max_uses: number;
  use_count: number;
  redeemed_by: number | null;
}

export const PRESET_LIMIT_FREE = 3;
export const PRESET_LIMIT_PREMIUM = 10;

// In-memory state (replaces bot.sqlite3 per AI Studio ephemeral container model)
export const userData = new Map<number, UserData>();
export const whitelist = new Set<number>();
export const blacklist = new Set<number>();
export const verifiedUsers = new Set<number>([OWNER_ID]);
export const apiTokens = new Map<string, ApiTokenEntry>();
export const sessions = new Map<string, SessionData>();
export const incidents: Incident[] = [];
export const presetsDb = new Map<number, PresetRecord[]>();
export const keysDb = new Map<string, KeyRecord>();

export const stats = {
  obfuscated: 0,
  failed: 0,
};

export let maintenanceMode = false;

export function setMaintenanceMode(val: boolean): void {
  maintenanceMode = val;
}

export function todayUtc(): string {
  return new Date().toISOString().slice(0, 10);
}

export function ensureUserData(uid: number): UserData {
  let ud = userData.get(uid);
  if (!ud) {
    ud = {
      uid,
      count: 0,
      date: todayUtc(),
      cooldown_until: 0,
      bonus: 0,
      premium_until: 0,
      gift_cooldown_until: 0,
      verified: verifiedUsers.has(uid) ? 1 : 0,
    };
    userData.set(uid, ud);
  }
  return ud;
}

export function isPremium(uid: number): boolean {
  if (uid === OWNER_ID || whitelist.has(uid)) return true;
  const ud = userData.get(uid);
  return ud ? Date.now() / 1000 < ud.premium_until : false;
}

export function isVerified(uid: number): boolean {
  if (uid === OWNER_ID) return true;
  return verifiedUsers.has(uid);
}

export function dailyCount(uid: number): number {
  const ud = userData.get(uid);
  if (!ud) return 0;
  return ud.date === todayUtc() ? ud.count : 0;
}

export function effectiveLimit(uid: number): number {
  if (uid === OWNER_ID) return 10 ** 9;
  const ud = userData.get(uid);
  return BASE_DAILY_LIMIT + (ud?.bonus ?? 0);
}

export function onCooldown(uid: number): number {
  const ud = userData.get(uid);
  if (!ud) return 0;
  return Math.max(0, ud.cooldown_until - Date.now() / 1000);
}

export function recordUsage(uid: number, premium: boolean): void {
  const today = todayUtc();
  const ud = ensureUserData(uid);
  if (ud.date !== today) {
    ud.count = 0;
    ud.date = today;
  }
  ud.count += 1;
  if (!premium) {
    ud.cooldown_until = Date.now() / 1000 + COOLDOWN_SECS;
  }
}

export function presetLimit(uid: number): number {
  return isPremium(uid) ? PRESET_LIMIT_PREMIUM : PRESET_LIMIT_FREE;
}

export function listPresets(uid: number): PresetRecord[] {
  return [...(presetsDb.get(uid) || [])];
}

export function getPreset(uid: number, name: string): PresetRecord | null {
  const target = name.toLowerCase();
  return (presetsDb.get(uid) || []).find((p) => p.name.toLowerCase() === target) || null;
}

export function savePresetRecord(
  uid: number,
  name: string,
  level: 'basic' | 'ultra',
  expiration: boolean,
  preserveName: boolean,
  disabledLayers: string[]
): PresetRecord {
  const list = presetsDb.get(uid) || [];
  const target = name.toLowerCase();
  const record: PresetRecord = {
    name,
    level,
    expiration,
    preserve_name: preserveName,
    disabled_layers: disabledLayers,
    layers: disabledLayers.join(','),
    created_at: todayUtc(),
  };
  const idx = list.findIndex((p) => p.name.toLowerCase() === target);
  if (idx >= 0) {
    list[idx] = record;
  } else {
    list.push(record);
  }
  presetsDb.set(uid, list);
  return record;
}

export function deletePresetRecord(uid: number, name: string): boolean {
  const list = presetsDb.get(uid);
  if (!list) return false;
  const target = name.toLowerCase();
  const idx = list.findIndex((p) => p.name.toLowerCase() === target);
  if (idx < 0) return false;
  list.splice(idx, 1);
  return true;
}

export function createSession(uid: number, username: string, avatar: string): string {
  const sid = crypto.randomBytes(24).toString('hex');
  const now = Date.now() / 1000;
  sessions.set(sid, {
    session_id: sid,
    uid,
    username,
    avatar,
    created_at: now,
    expires_at: now + 7 * 24 * 3600,
  });
  return sid;
}

export function getSession(sid: string): SessionData | null {
  const s = sessions.get(sid);
  if (!s) return null;
  if (Date.now() / 1000 > s.expires_at) {
    sessions.delete(sid);
    return null;
  }
  return s;
}

export function deleteSession(sid: string): void {
  sessions.delete(sid);
}

export interface DeleteUserSummary {
  user_data: number;
  presets: number;
  api_tokens: number;
  sessions: number;
  keys_unlinked: number;
  whitelist: number;
  blacklist: number;
}

export function deleteUserData(uid: number, clearModerationLists = false): DeleteUserSummary {
  const summary: DeleteUserSummary = {
    user_data: 0,
    presets: 0,
    api_tokens: 0,
    sessions: 0,
    keys_unlinked: 0,
    whitelist: 0,
    blacklist: 0,
  };

  if (userData.delete(uid)) {
    summary.user_data = 1;
  }
  if (verifiedUsers.delete(uid)) {
    summary.user_data = Math.max(summary.user_data, 1);
  }
  const userPresets = presetsDb.get(uid);
  if (userPresets) {
    summary.presets = userPresets.length;
    presetsDb.delete(uid);
  }
  for (const [token, entry] of apiTokens.entries()) {
    if (Number(entry.uid) === uid) {
      apiTokens.delete(token);
      summary.api_tokens += 1;
    }
  }
  for (const [sid, session] of sessions.entries()) {
    if (Number(session.uid) === uid) {
      sessions.delete(sid);
      summary.sessions += 1;
    }
  }
  for (const rec of keysDb.values()) {
    if (rec.redeemed_by === uid) {
      rec.redeemed_by = null;
      summary.keys_unlinked += 1;
    }
  }
  if (clearModerationLists) {
    if (whitelist.delete(uid)) summary.whitelist = 1;
    if (blacklist.delete(uid)) summary.blacklist = 1;
  }

  return summary;
}
