import crypto from 'node:crypto';

export const BASE_DAILY_LIMIT = 5;
export const COOLDOWN_SECS = 300;
export const MAX_INPUT_BYTES = 2 * 1024 * 1024; // 2 MB — premium
export const FREE_MAX_BYTES = 500 * 1024; // 500 KB — free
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

// In-memory state (replaces bot.sqlite3 per AI Studio ephemeral container model)
export const userData = new Map<number, UserData>();
export const whitelist = new Set<number>();
export const blacklist = new Set<number>();
export const verifiedUsers = new Set<number>([OWNER_ID]);
export const apiTokens = new Map<string, ApiTokenEntry>();
export const sessions = new Map<string, SessionData>();
export const incidents: Incident[] = [];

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
  let ud = userData.get(uid);
  if (!ud) {
    ud = {
      uid,
      count: 0,
      date: today,
      cooldown_until: 0,
      bonus: 0,
      premium_until: 0,
      gift_cooldown_until: 0,
      verified: verifiedUsers.has(uid) ? 1 : 0,
    };
    userData.set(uid, ud);
  }
  if (ud.date !== today) {
    ud.count = 0;
    ud.date = today;
  }
  ud.count += 1;
  if (!premium) {
    ud.cooldown_until = Date.now() / 1000 + COOLDOWN_SECS;
  }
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
