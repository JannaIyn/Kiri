"""Kiri — Lua/Luau obfuscation bot.

This is the main module: configuration, state, database, UI components,
obfuscation engine, events/tasks, and bot startup.
Command handlers live in commands/.
"""

import asyncio
import io
import os
import random
import re
import resource
import secrets
import shutil
import sqlite3
import string
import subprocess
import time
import urllib.parse
import zipfile
from datetime import datetime, timezone, timedelta
from itertools import cycle

import discord
from discord import app_commands
from discord.ext import commands, tasks
import requests


# ──────────────────────────────────────────────────────────────────────────────
# CONFIGURATION — brand, environment, limits, binary paths
# ──────────────────────────────────────────────────────────────────────────────
BOT_NAME    = "Kiri"
VERSION     = "1.0.0 beta"
EMBED_COLOR = 0xA855F7
ERR_COLOR   = 0xFF4C4C
OK_COLOR    = 0x22C55E

TOKEN     = os.environ["DISCORD_TOKEN"]
OWNER_ID  = int(os.environ.get("OWNER_ID", "1105785810789347399"))

# BOT_ENV selects which emoji set to use: "prod" = live bot, "test" = test bot
# Set BOT_ENV="prod" in environment variables to use the production emoji set.
# Defaults to "test" so the development bot works out of the box.
_BOT_ENV = os.environ.get("BOT_ENV", "test").strip().lower()

_EMOJIS_PROD = {
    "ok":         "<a:check:1504148014963491047>",
    "err":        "<a:cross:1504148020676005968>",
    "processing": "<a:processing:1503742141720166400>",
    "warning":    "<:warning:1503774869786202112>",
}
_EMOJIS_TEST = {
    "ok":         "<a:check:1504147810327593121>",
    "err":        "<a:cross:1504147816367390922>",
    "processing": "<a:processing:1503765437744283748>",
    "warning":    "<:warning:1503774583331885270>",
}

_emojis          = _EMOJIS_PROD if _BOT_ENV == "prod" else _EMOJIS_TEST
EMOJI_OK         = _emojis["ok"]
EMOJI_ERR        = _emojis["err"]
EMOJI_PROCESSING = _emojis["processing"]
EMOJI_WARNING    = _emojis["warning"]

def _int_env(name: str) -> int | None:
    v = os.environ.get(name, "").strip()
    return int(v) if v.isdigit() else None

OBFUSCATE_CHANNEL_ID = _int_env("OBFUSCATE_CHANNEL_ID")
HOME_GUILD_ID        = _int_env("HOME_GUILD_ID")   # Discord server users must join to verify
STORAGE_TEMP_CH      = 1481426451382141102
STORAGE_PERM_CH      = 1489915291008893111
ERROR_LOG_CH         = 1491982106673418352
MALICIOUS_LOG_CH        = 1504373888040046623
DARKLUA_STORAGE_TEMP_CH = 1504658346425450667
DARKLUA_STORAGE_PERM_CH = 1504658727331168487
ALLOWED_BOT_CHANNELS = {1490180886690271235, 1156411899378946080, 1497172349458583562}

BASE_DAILY_LIMIT  = 3
COOLDOWN_SECS     = 300
MAX_INPUT_BYTES   = 2 * 1024 * 1024   # 2 MB — premium users
FREE_MAX_BYTES    = 100 * 1024         # 100 KB — free users
OBFUSCATE_TIMEOUT = 90
DOWNLOAD_TIMEOUT  = 15
TEMP_STORAGE_TTL  = 15 * 60   # seconds (15 minutes)

ALLOWED_EXT    = (".lua", ".txt")
LEVEL_MAP      = {"basic": 1, "b": 1, "1": 1, "ultra": 3, "u": 3, "3": 3}
LEVEL_NAMES    = {1: "Basic", 3: "Ultra"}

UPLOADS_DIR    = "uploads"
OBFUSCATED_DIR = "obfuscated"

LUA_BIN = (
    shutil.which("lua5.4") or
    shutil.which("lua") or
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "bin", "lua5.4")
)

# Ensure the bundled lua5.4 binary is executable (survives zip round-trips)
import stat as _stat_lua
try:
    os.chmod(LUA_BIN, os.stat(LUA_BIN).st_mode | _stat_lua.S_IEXEC | _stat_lua.S_IXGRP | _stat_lua.S_IXOTH)
except Exception:
    pass

# Log which Lua binary will be used and its version
try:
    _lua_ver = subprocess.check_output(
        [LUA_BIN, "-v"], stderr=subprocess.STDOUT, text=True
    ).strip()
except Exception as _e:
    _lua_ver = f"(could not detect: {_e})"
print(f"[LUA] Using binary: {LUA_BIN!r}  →  {_lua_ver}")

DARKLUA_BIN = (
    shutil.which("darklua") or
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "bin", "darklua")
)
import stat as _stat
try:
    os.chmod(DARKLUA_BIN, os.stat(DARKLUA_BIN).st_mode | _stat.S_IEXEC | _stat.S_IXGRP | _stat.S_IXOTH)
except Exception:
    pass
try:
    _dlua_ver = subprocess.check_output(
        [DARKLUA_BIN, "--version"], stderr=subprocess.STDOUT, text=True
    ).strip()
except Exception as _e:
    _dlua_ver = f"(could not detect: {_e})"
print(f"[DARKLUA] Using binary: {DARKLUA_BIN!r}  →  {_dlua_ver}")

# ──────────────────────────────────────────────────────────────────────────────
# STATE — mutable runtime counters and flags
# ──────────────────────────────────────────────────────────────────────────────
START_TIME       = time.time()
files_obfuscated = 0
files_failed     = 0

def _inc_web_stat(ok: bool) -> None:
    """Increment the global obfuscation counters for web API requests."""
    global files_obfuscated, files_failed
    if ok:
        files_obfuscated += 1
        _db_exec(
            "INSERT INTO stats(key, value) VALUES('files_obfuscated', 1) "
            "ON CONFLICT(key) DO UPDATE SET value=value+1"
        )
    else:
        files_failed += 1
        _db_exec(
            "INSERT INTO stats(key, value) VALUES('files_failed', 1) "
            "ON CONFLICT(key) DO UPDATE SET value=value+1"
        )

# uid → premium_until value we already DM'd them about (to avoid repeating)
_expiry_notified: dict[int, float] = {}

# Maintenance mode — blocks all obfuscation when True (owner can toggle)
_maintenance_mode: bool = False

# ──────────────────────────────────────────────────────────────────────────────
# DATABASE — connection, schema, load, save, user/key/stats helpers
# ──────────────────────────────────────────────────────────────────────────────
def _resolve_db_path() -> str:
    explicit = os.environ.get("BOT_DB_PATH", "").strip()
    if explicit:
        return explicit
    vol = os.environ.get("RAILWAY_VOLUME_MOUNT_PATH", "").strip()
    if vol:
        return os.path.join(vol, "bot.sqlite3")
    if os.path.isdir("/data") and os.access("/data", os.W_OK):
        return "/data/bot.sqlite3"
    return "bot.sqlite3"


DB_PATH = _resolve_db_path()
_db_dir = os.path.dirname(os.path.abspath(DB_PATH))
if _db_dir:
    os.makedirs(_db_dir, exist_ok=True)
print(f"[DB] Using SQLite path: {DB_PATH!r}")

whitelist: dict[int, dict] = {}
blacklist: dict[int, dict] = {}
user_data: dict[int, dict] = {}
keys_db:     dict[str, dict] = {}
api_tokens:  dict[str, dict] = {}   # token -> {uid, created_at}
verified:    set[int]        = set() # UIDs who have run /verify

# Derive website URL from DISCORD_REDIRECT_URI so the bot can link to it
def _website_url() -> str:
    base = os.environ.get("WEBSITE_URL", "")
    if base:
        return base.rstrip("/")
    ru = os.environ.get("DISCORD_REDIRECT_URI", "")
    if ru:
        import urllib.parse as _up
        p = _up.urlparse(ru)
        return f"{p.scheme}://{p.netloc}"
    return ""

_db_lock = asyncio.Lock()


def _db_conn() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, timeout=30.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA synchronous=NORMAL")
    return conn


def _db_exec(sql: str, params: tuple = ()) -> None:
    conn = _db_conn()
    try:
        conn.execute(sql, params)
        conn.commit()
    finally:
        conn.close()


def _db_init() -> None:
    conn = _db_conn()
    try:
        conn.executescript("""
            CREATE TABLE IF NOT EXISTS whitelist (
                uid INTEGER PRIMARY KEY, added_by INTEGER, added_at TEXT, role_id INTEGER
            );
            CREATE TABLE IF NOT EXISTS blacklist (
                uid INTEGER PRIMARY KEY, added_by INTEGER, added_at TEXT
            );
            CREATE TABLE IF NOT EXISTS user_data (
                uid INTEGER PRIMARY KEY, count INTEGER, date TEXT,
                cooldown_until REAL, bonus INTEGER, premium_until REAL
            );
            CREATE TABLE IF NOT EXISTS keys (
                key TEXT PRIMARY KEY, duration_days INTEGER, issued_by INTEGER,
                issued_at TEXT, expires INTEGER, max_uses INTEGER, use_count INTEGER,
                redeemed_by INTEGER
            );
        """)
        conn.commit()
        conn.executescript("""
            CREATE TABLE IF NOT EXISTS stats (
                key TEXT PRIMARY KEY, value INTEGER NOT NULL DEFAULT 0
            );
            CREATE TABLE IF NOT EXISTS api_tokens (
                token TEXT PRIMARY KEY,
                uid INTEGER NOT NULL,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS sessions (
                session_id TEXT PRIMARY KEY,
                uid INTEGER NOT NULL,
                username TEXT,
                avatar TEXT,
                created_at REAL NOT NULL,
                expires_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS incidents (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                body TEXT NOT NULL,
                severity TEXT NOT NULL DEFAULT 'info',
                status TEXT NOT NULL DEFAULT 'investigating',
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL,
                resolved_at REAL
            );
            CREATE TABLE IF NOT EXISTS presets (
                uid INTEGER NOT NULL,
                name TEXT NOT NULL COLLATE NOCASE,
                level TEXT NOT NULL DEFAULT 'basic',
                expiration INTEGER NOT NULL DEFAULT 1,
                preserve_name INTEGER NOT NULL DEFAULT 0,
                layers TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL,
                PRIMARY KEY (uid, name)
            );
        """)
        conn.commit()
        for migration in [
            "ALTER TABLE whitelist ADD COLUMN role_id INTEGER",
            "ALTER TABLE keys ADD COLUMN max_uses INTEGER",
            "ALTER TABLE keys ADD COLUMN use_count INTEGER",
            "ALTER TABLE user_data ADD COLUMN gift_cooldown_until REAL",
            "ALTER TABLE user_data ADD COLUMN verified INTEGER DEFAULT 0",
            "ALTER TABLE presets ADD COLUMN layers TEXT NOT NULL DEFAULT ''",
        ]:
            try:
                conn.execute(migration)
                conn.commit()
            except sqlite3.OperationalError:
                pass
        # Remove old sequential incident IDs (test data / pre-6-digit-ID era)
        try:
            conn.execute("DELETE FROM incidents WHERE id < 100000")
            conn.commit()
        except Exception:
            pass
    finally:
        conn.close()


async def _db_load_all() -> None:
    async with _db_lock:
        conn = _db_conn()
        try:
            whitelist.clear()
            whitelist.update({
                int(r["uid"]): {
                    "uid": int(r["uid"]), "added_by": r["added_by"],
                    "added_at": r["added_at"], "role_id": r["role_id"],
                }
                for r in conn.execute("SELECT uid, added_by, added_at, role_id FROM whitelist")
            })
            blacklist.clear()
            blacklist.update({
                int(r["uid"]): {"uid": int(r["uid"]), "added_by": r["added_by"], "added_at": r["added_at"]}
                for r in conn.execute("SELECT uid, added_by, added_at FROM blacklist")
            })
            _rows = list(conn.execute("SELECT uid, count, date, cooldown_until, bonus, premium_until, gift_cooldown_until, verified FROM user_data"))
            user_data.clear()
            user_data.update({
                int(r["uid"]): {
                    "uid": int(r["uid"]), "count": int(r["count"] or 0),
                    "date": r["date"] or _today(), "cooldown_until": float(r["cooldown_until"] or 0.0),
                    "bonus": int(r["bonus"] or 0), "premium_until": float(r["premium_until"] or 0.0),
                    "gift_cooldown_until": float(r["gift_cooldown_until"] or 0.0),
                    "verified": int(r["verified"] or 0),
                }
                for r in _rows
            })
            verified.clear()
            verified.update(int(r["uid"]) for r in _rows if int(r["verified"] or 0))
            keys_db.clear()
            keys_db.update({
                str(r["key"]): {
                    "key": str(r["key"]), "duration_days": int(r["duration_days"] or 30),
                    "issued_by": int(r["issued_by"] or 0), "issued_at": r["issued_at"] or _today(),
                    "expires": int(r["expires"] or 0),
                    "max_uses": int(r["max_uses"] or 1),
                    "use_count": int(r["use_count"] or 0),
                    "redeemed_by": r["redeemed_by"],
                }
                for r in conn.execute("SELECT key, duration_days, issued_by, issued_at, expires, max_uses, use_count, redeemed_by FROM keys")
            })
            api_tokens.clear()
            api_tokens.update({
                str(r["token"]): {"uid": int(r["uid"]), "created_at": r["created_at"]}
                for r in conn.execute("SELECT token, uid, created_at FROM api_tokens")
            })
        finally:
            conn.close()
    # ── Load persistent stats ──────────────────────────────────────────────────
    global files_obfuscated, files_failed, _maintenance_mode
    conn2 = _db_conn()
    try:
        for row in conn2.execute("SELECT key, value FROM stats WHERE key IN ('files_obfuscated','files_failed','maintenance_mode')"):
            if row["key"] == "files_obfuscated":
                files_obfuscated = int(row["value"])
            elif row["key"] == "files_failed":
                files_failed = int(row["value"])
            elif row["key"] == "maintenance_mode":
                _maintenance_mode = bool(int(row["value"]))
    finally:
        conn2.close()
    print(f"[DB] WL={len(whitelist)} BL={len(blacklist)} users={len(user_data)} keys={len(keys_db)} stats(ok={files_obfuscated},err={files_failed}) maintenance={_maintenance_mode}")


async def _refresh_runtime_state() -> None:
    await _db_load_all()


async def _save_user(uid: int) -> None:
    ud = user_data[uid]
    _db_exec(
        "INSERT INTO user_data(uid, count, date, cooldown_until, bonus, premium_until, gift_cooldown_until, verified) VALUES(?,?,?,?,?,?,?,?) "
        "ON CONFLICT(uid) DO UPDATE SET count=excluded.count, date=excluded.date, "
        "cooldown_until=excluded.cooldown_until, bonus=excluded.bonus, premium_until=excluded.premium_until, "
        "gift_cooldown_until=excluded.gift_cooldown_until, verified=excluded.verified",
        (uid, int(ud.get("count", 0)), ud.get("date", _today()),
         float(ud.get("cooldown_until", 0.0)), int(ud.get("bonus", 0)), float(ud.get("premium_until", 0.0)),
         float(ud.get("gift_cooldown_until", 0.0)), int(ud.get("verified", 0))),
    )


# ──────────────────────────────────────────────────────────────────────────────
# BOT — client instance
# ──────────────────────────────────────────────────────────────────────────────
intents = discord.Intents.default()
intents.message_content = True
intents.members = True
bot = commands.Bot(
    command_prefix=[".", "!"],
    intents=intents,
    help_command=None,
    allowed_mentions=discord.AllowedMentions(replied_user=False),
)

_status_msgs = cycle([
    "protecting your scripts",
    "use .obf to obfuscate",
    f"{BOT_NAME} {VERSION}",
    ".cmds for commands",
])

# ──────────────────────────────────────────────────────────────────────────────
# UI COMPONENTS — response helpers, persistent buttons, views, log cards
# ──────────────────────────────────────────────────────────────────────────────
def _make_view(
    title: str,
    desc: str | None = None,
    fields: list[tuple[str, str]] | None = None,
    thumbnail_url: str | None = None,
) -> discord.ui.LayoutView:
    children: list = []

    if thumbnail_url:
        children.append(discord.ui.Section(
            discord.ui.TextDisplay(f"## {title}"),
            accessory=discord.ui.Thumbnail(thumbnail_url),
        ))
    else:
        children.append(discord.ui.TextDisplay(f"## {title}"))

    if desc:
        children.append(discord.ui.Separator(visible=False))
        children.append(discord.ui.TextDisplay(desc))

    if fields:
        for name, value in fields:
            children.append(discord.ui.Separator(visible=False))
            children.append(discord.ui.TextDisplay(f"**{name}**\n{value}"))

    children.append(discord.ui.Separator(visible=False))
    children.append(discord.ui.TextDisplay(f"-# {BOT_NAME}  •  {VERSION}"))

    container = discord.ui.Container(*children)
    view = discord.ui.LayoutView(timeout=None)
    view.add_item(container)
    return view


def _err(title: str, desc: str, fields: list[tuple[str, str]] | None = None) -> discord.ui.LayoutView:
    return _make_view(f"{EMOJI_ERR}  {title}", desc, fields)


def _ok(title: str, desc: str | None = None, fields: list[tuple[str, str]] | None = None) -> discord.ui.LayoutView:
    return _make_view(f"{EMOJI_OK}  {title}", desc, fields)


def _embed(
    title: str,
    desc: str | None = None,
    fields: list[tuple[str, str]] | None = None,
    thumbnail_url: str | None = None,
) -> discord.ui.LayoutView:
    return _make_view(title, desc, fields, thumbnail_url)


def _warn(title: str, desc: str, fields: list[tuple[str, str]] | None = None) -> discord.ui.LayoutView:
    return _make_view(f"{EMOJI_WARNING}  {title}", desc, fields)


def _processing(desc: str = "Your script is being obfuscated. Please wait.") -> discord.ui.LayoutView:
    return _make_view(f"{EMOJI_PROCESSING}  Processing...", desc)


class _PermDeleteButton(
    discord.ui.DynamicItem[discord.ui.Button],
    template=r"perm_del:(?P<msg_id>\d+):(?P<ch_id>\d+)",
):
    """
    DynamicItem that encodes the user's success-message location in its
    custom_id so the Delete callback works even after a bot restart.
    custom_id format:  perm_del:{success_msg_id}:{success_channel_id}
    """

    def __init__(self, msg_id: int, ch_id: int) -> None:
        super().__init__(
            discord.ui.Button(
                label="Delete",
                style=discord.ButtonStyle.danger,
                custom_id=f"perm_del:{msg_id}:{ch_id}",
            )
        )
        self.msg_id = msg_id
        self.ch_id  = ch_id

    @classmethod
    async def from_custom_id(
        cls,
        interaction: discord.Interaction,
        item: discord.ui.Item,
        match: re.Match[str],
    ) -> "_PermDeleteButton":
        return cls(int(match["msg_id"]), int(match["ch_id"]))

    async def callback(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != OWNER_ID:
            await interaction.response.send_message(
                view=_err("Permission Denied", "Only the bot owner can delete files."),
                ephemeral=True,
            )
            return
        await interaction.response.defer()
        try:
            await interaction.message.delete()
        except Exception as ex:
            print(f"[PERM] delete storage msg error: {ex!r}")
        try:
            ch  = bot.get_channel(self.ch_id) or await bot.fetch_channel(self.ch_id)
            msg = await ch.fetch_message(self.msg_id)
            # Reconstruct the existing view and swap only the "Click Here" link
            # so the rest of the success message (stats, filename, etc.) stays intact.
            view = discord.ui.LayoutView.from_message(msg, timeout=None)
            for item in view.walk_children():
                if isinstance(item, discord.ui.TextDisplay) and "Click Here" in item.content:
                    item.content = re.sub(
                        r'\*\*\[__\[Click Here\]__\]\([^)]*\)\*\*',
                        '`File Missing`',
                        item.content,
                    )
                    break
            await msg.edit(view=view)
        except Exception as ex:
            print(f"[PERM] edit success_msg error: {ex!r}")


class _PermStorageView(discord.ui.LayoutView):
    """
    Sent to STORAGE_PERM_CH.  Contains:
      • A Container with file metadata
      • A File component so the attachment renders inside the ComponentsV2 message
      • An ActionRow with a Download link button and a persistent Delete button
    """

    def __init__(
        self,
        file_url:       str,
        out_fname:      str,
        user_str:       str,
        level_name:     str,
        success_msg_id: int,
        success_ch_id:  int,
    ) -> None:
        super().__init__(timeout=None)

        self.add_item(discord.ui.Container(
            discord.ui.TextDisplay("## 📦  Permanent Storage"),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(
                f"`{out_fname}`\nUser: `{user_str}`\nLevel: {level_name}"
            ),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(f"-# {BOT_NAME}  •  {VERSION}"),
        ))

        # Makes the uploaded file visible inside the ComponentsV2 message
        self.add_item(discord.ui.File(f"attachment://{out_fname}"))

        dl_btn  = discord.ui.Button(
            label="Download",
            style=discord.ButtonStyle.link,
            url=file_url,
        )
        del_item = _PermDeleteButton(success_msg_id, success_ch_id)

        # Buttons must live inside an ActionRow in a LayoutView
        self.add_item(discord.ui.ActionRow(dl_btn, del_item))


async def _update_err_status(msg: discord.Message, status: str) -> None:
    """Replace the Status line in an error-log message without touching anything else."""
    view = discord.ui.LayoutView.from_message(msg, timeout=None)
    for item in view.walk_children():
        if isinstance(item, discord.ui.TextDisplay) and "**Status:**" in item.content:
            item.content = re.sub(r'\*\*Status:\*\* .+', f'**Status:** {status}', item.content)
            break
    await msg.edit(view=view)


class _ErrResolveButton(
    discord.ui.DynamicItem[discord.ui.Button],
    template=r"err_resolve",
):
    def __init__(self) -> None:
        super().__init__(discord.ui.Button(
            label="Resolve",
            style=discord.ButtonStyle.success,
            custom_id="err_resolve",
        ))

    @classmethod
    async def from_custom_id(cls, interaction, item, match) -> "_ErrResolveButton":
        return cls()

    async def callback(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != OWNER_ID:
            await interaction.response.send_message(
                view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        await interaction.response.defer()
        try:
            await _update_err_status(interaction.message, f"{EMOJI_OK} Resolved")
        except Exception as ex:
            print(f"[ERRLOG] resolve error: {ex!r}")


class _ErrNoWorkButton(
    discord.ui.DynamicItem[discord.ui.Button],
    template=r"err_nowork",
):
    def __init__(self) -> None:
        super().__init__(discord.ui.Button(
            label="Not Working",
            style=discord.ButtonStyle.secondary,
            custom_id="err_nowork",
        ))

    @classmethod
    async def from_custom_id(cls, interaction, item, match) -> "_ErrNoWorkButton":
        return cls()

    async def callback(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != OWNER_ID:
            await interaction.response.send_message(
                view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        await interaction.response.defer()
        try:
            await _update_err_status(interaction.message, "⚫ Not Working")
        except Exception as ex:
            print(f"[ERRLOG] nowork error: {ex!r}")


class _ErrReobfButton(
    discord.ui.DynamicItem[discord.ui.Button],
    template=r"err_reobf",
):
    def __init__(self) -> None:
        super().__init__(discord.ui.Button(
            label="Reobfuscate",
            style=discord.ButtonStyle.primary,
            custom_id="err_reobf",
        ))

    @classmethod
    async def from_custom_id(cls, interaction, item, match) -> "_ErrReobfButton":
        return cls()

    async def callback(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != OWNER_ID:
            await interaction.response.send_message(
                view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        await interaction.response.defer(thinking=True)

        # ComponentsV2 interaction messages don't populate .attachments;
        # the file URL is already stored on the Download link button — find it.
        file_url = None
        def _find_link_url(components) -> None:
            nonlocal file_url
            for comp in components:
                if file_url:
                    return
                url = getattr(comp, "url", None)
                if url:
                    file_url = url
                    return
                children = getattr(comp, "children", None)
                if children:
                    _find_link_url(children)
        _find_link_url(interaction.message.components)

        if not file_url:
            await interaction.followup.send(
                view=_err("No File", "Could not locate the download URL for this script."),
                ephemeral=True)
            return

        try:
            raw = await asyncio.to_thread(_download, file_url)
        except Exception as ex:
            await interaction.followup.send(
                view=_err("Download Failed", f"`{ex!r}`"), ephemeral=True)
            return

        os.makedirs(UPLOADS_DIR, exist_ok=True)
        os.makedirs(OBFUSCATED_DIR, exist_ok=True)
        # Use a per-request random token to avoid temp-file collisions.
        in_path  = os.path.join(UPLOADS_DIR,    f"reobf_{secrets.token_hex(12)}.lua")
        out_fname = _random_out_name()
        out_path  = os.path.join(OBFUSCATED_DIR, out_fname)

        try:
            with open(in_path, "wb") as fh:
                fh.write(raw)
        except OSError as ex:
            await interaction.followup.send(
                view=_err("Internal Error", f"Could not save file: `{ex!r}`"), ephemeral=True)
            return

        ok, info = await asyncio.to_thread(obfuscate_file, in_path, out_path, 1)
        try:
            if os.path.exists(in_path): os.remove(in_path)
        except OSError: pass

        if not ok:
            await interaction.followup.send(
                view=_err("Still Failing", info[:1900]), ephemeral=True)
            try: os.remove(out_path)
            except OSError: pass
            return

        file_url = "#"
        try:
            perm = bot.get_channel(STORAGE_PERM_CH)
            if perm:
                sm = await perm.send(file=discord.File(out_path, filename=out_fname))
                file_url = sm.attachments[0].url
        except Exception as ex:
            print(f"[ERRLOG] reobf upload error: {ex!r}")
        finally:
            try: os.remove(out_path)
            except OSError: pass

        await interaction.followup.send(
            view=_ok("Reobfuscation Complete",
                     f"**[__[Download]__]({file_url})**"),
            ephemeral=True,
        )
        try:
            await _update_err_status(interaction.message, "🟢 Resolved (Reobfuscated)")
        except Exception as ex:
            print(f"[ERRLOG] reobf status update error: {ex!r}")


class _ErrorLogView(discord.ui.LayoutView):
    """Sent to ERROR_LOG_CH when an obfuscation fails."""

    def __init__(self, file_url: str, out_fname: str, user_str: str,
                 level_name: str, error_info: str) -> None:
        super().__init__(timeout=None)

        short_err = error_info[:800] + ("…" if len(error_info) > 800 else "")
        self.add_item(discord.ui.Container(
            discord.ui.TextDisplay(f"## {EMOJI_ERR}  Obfuscation Error"),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(
                f"**File:** `{out_fname}`\n"
                f"**User:** `{user_str}`\n"
                f"**Level:** {level_name}\n\n"
                f"**Error:**\n{short_err}\n\n"
                f"**Status:** 🔴 Pending"
            ),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(f"-# {BOT_NAME}  •  {VERSION}"),
        ))

        self.add_item(discord.ui.ActionRow(
            discord.ui.Button(label="Download",     style=discord.ButtonStyle.link,      url=file_url),
            _ErrReobfButton(),
            _ErrResolveButton(),
            _ErrNoWorkButton(),
        ))


# Each entry: (regex_pattern, human_label).  Patterns are case-insensitive.
_MALICIOUS_PATTERNS: list[tuple[str, str]] = [
    # Discord / webhook exfiltration
    (r"discord\.com/api/webhooks/",            "Discord webhook URL"),
    (r"discordapp\.com/api/webhooks/",         "Discord webhook URL (legacy)"),
    (r"hooks\.slack\.com/",                    "Slack webhook URL"),
    # Executor HTTP APIs
    (r"\bhttp_request\s*[\({]",               "HTTP request (executor API)"),
    (r"\bsyn\.request\s*[\({]",               "HTTP request (Synapse)"),
    (r"\bfluxus_request\s*[\({]",             "HTTP request (Fluxus)"),
    (r"\bkrnl_request\s*[\({]",               "HTTP request (KRNL)"),
    (r"\brconsoleprint\b",                     "rConsole (executor debug output)"),
    # HttpService to external URLs
    (r"HttpService[^\"'\n]{0,60}(?:GetAsync|PostAsync|RequestAsync)[^\"'\n]{0,80}https?://(?!(?:www\.)?roblox\.com)",
                                               "HttpService request to non-Roblox URL"),
    # Executor filesystem
    (r"\bwritefile\s*\(",                      "file write (writefile)"),
    (r"\bappendfile\s*\(",                     "file append (appendfile)"),
    (r"\bdelfile\s*\(",                        "file delete (delfile)"),
    # OS / shell
    (r"\bos\.execute\s*\(",                    "OS command execution"),
    (r"\bio\.popen\s*\(",                      "IO pipe (shell access)"),
    # Clipboard (used by token stealers)
    (r"\bgetclipboard\s*\(\s*\)",              "clipboard read"),
    (r"\bsetclipboard\s*\(",                   "clipboard write"),
    # Hardcoded Discord bot token shape
    (r"[A-Za-z0-9_-]{24}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{27,38}",
                                               "hardcoded bot token"),
    # Remote loadstring / dynamic execution sourced from network
    (r"loadstring\s*\([^)]{0,120}(?:GetAsync|PostAsync|http_request|request)\b",
                                               "remote code execution via loadstring"),
]


def _scan_malicious(content: bytes) -> list[str]:
    """Return a list of human-readable labels for every pattern that matched."""
    text = content.decode("utf-8", errors="replace")
    hits: list[str] = []
    for pattern, label in _MALICIOUS_PATTERNS:
        if re.search(pattern, text, re.IGNORECASE | re.DOTALL):
            hits.append(label)
    return hits


class _MalSafeButton(
    discord.ui.DynamicItem[discord.ui.Button],
    template=r"mal_safe:(?P<uid>\d+)",
):
    def __init__(self, uid: int) -> None:
        super().__init__(discord.ui.Button(
            label="Safe Script",
            style=discord.ButtonStyle.success,
            custom_id=f"mal_safe:{uid}",
        ))
        self._uid = uid

    @classmethod
    async def from_custom_id(cls, interaction, item, match) -> "_MalSafeButton":
        return cls(int(match["uid"]))

    async def callback(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != OWNER_ID:
            await interaction.response.send_message(
                view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        await interaction.response.defer(thinking=True)

        uid = self._uid

        # ── Unblacklist ───────────────────────────────────────────────────────
        if uid in blacklist:
            blacklist.pop(uid, None)
            _db_exec("DELETE FROM blacklist WHERE uid=?", (uid,))

        # ── Find script URL from Download link button ─────────────────────────
        file_url = None
        def _find_url(comps):
            nonlocal file_url
            for c in comps:
                if file_url: return
                u = getattr(c, "url", None)
                if u: file_url = u; return
                kids = getattr(c, "children", None)
                if kids: _find_url(kids)
        _find_url(interaction.message.components)

        if not file_url:
            await interaction.followup.send(
                view=_err("No File", "Could not locate the script URL."), ephemeral=True)
            return

        try:
            raw = await asyncio.to_thread(_download, file_url)
        except Exception as ex:
            await interaction.followup.send(
                view=_err("Download Failed", f"`{ex!r}`"), ephemeral=True)
            return

        os.makedirs(UPLOADS_DIR,    exist_ok=True)
        os.makedirs(OBFUSCATED_DIR, exist_ok=True)
        # Use a per-request random token to avoid temp-file collisions.
        in_path   = os.path.join(UPLOADS_DIR,    f"malsafe_{secrets.token_hex(12)}.lua")
        out_fname = _random_out_name()
        out_path  = os.path.join(OBFUSCATED_DIR, out_fname)

        try:
            with open(in_path, "wb") as fh: fh.write(raw)
        except OSError as ex:
            await interaction.followup.send(
                view=_err("Internal Error", f"Could not save file: `{ex!r}`"), ephemeral=True)
            return

        ok, info = await asyncio.to_thread(obfuscate_file, in_path, out_path, 1)
        try:
            if os.path.exists(in_path): os.remove(in_path)
        except OSError: pass

        if not ok:
            await interaction.followup.send(
                view=_err("Obfuscation Failed", _prettify_obf_error(info)), ephemeral=True)
            try: os.remove(out_path)
            except OSError: pass
            return

        # ── Upload and DM the user ────────────────────────────────────────────
        file_dl_url = "#"
        try:
            perm = bot.get_channel(STORAGE_PERM_CH)
            if perm:
                sm  = await perm.send(file=discord.File(out_path, filename=out_fname))
                file_dl_url = sm.attachments[0].url
        except Exception as ex:
            print(f"[MALLOG] safe upload error: {ex!r}")
        finally:
            try: os.remove(out_path)
            except OSError: pass

        try:
            target = await bot.fetch_user(uid)
            await target.send(view=_ok(
                "Obfuscation Complete",
                f"Your script has been reviewed and is ready.\n\n**[__[Download]__]({file_dl_url})**",
            ))
        except Exception as ex:
            print(f"[MALLOG] safe DM error: {ex!r}")
            await interaction.followup.send(
                view=_warn("DM Failed", f"Could not DM user `{uid}`. URL: {file_dl_url}"),
                ephemeral=True)

        await interaction.followup.send(
            view=_ok("Done", f"Script cleared, user `{uid}` unblacklisted and notified."),
            ephemeral=True)
        try:
            await _update_mal_status(interaction.message, f"{EMOJI_OK} Cleared — user notified")
        except Exception as ex:
            print(f"[MALLOG] status update error: {ex!r}")


class _MalBanButton(
    discord.ui.DynamicItem[discord.ui.Button],
    template=r"mal_ban:(?P<uid>\d+)",
):
    def __init__(self, uid: int) -> None:
        super().__init__(discord.ui.Button(
            label="Ban",
            style=discord.ButtonStyle.danger,
            custom_id=f"mal_ban:{uid}",
        ))
        self._uid = uid

    @classmethod
    async def from_custom_id(cls, interaction, item, match) -> "_MalBanButton":
        return cls(int(match["uid"]))

    async def callback(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != OWNER_ID:
            await interaction.response.send_message(
                view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        await interaction.response.defer(thinking=True)

        uid = self._uid
        notes: list[str] = []

        # ── Discord guild ban ─────────────────────────────────────────────────
        if interaction.guild:
            try:
                await interaction.guild.ban(
                    discord.Object(uid),
                    reason=f"Malicious script detected — actioned by owner via bot",
                    delete_message_days=0,
                )
                notes.append("Banned from guild")
            except discord.Forbidden:
                notes.append("Guild ban failed (missing permissions)")
            except discord.NotFound:
                notes.append("User not found in guild (may already be gone)")
            except Exception as ex:
                notes.append(f"Guild ban error: `{ex!r}`")
        else:
            notes.append("No guild context — guild ban skipped")

        # ── Ensure blacklisted ────────────────────────────────────────────────
        if uid not in blacklist:
            rec = {"uid": uid, "added_by": OWNER_ID, "added_at": _today()}
            _db_exec(
                "INSERT INTO blacklist(uid, added_by, added_at) VALUES(?,?,?) "
                "ON CONFLICT(uid) DO UPDATE SET added_by=excluded.added_by, added_at=excluded.added_at",
                (uid, OWNER_ID, _today()),
            )
            blacklist[uid] = rec
            notes.append("Bot-blacklisted")

        detail = " · ".join(notes)
        await interaction.followup.send(
            view=_ok("Action Complete", detail), ephemeral=True)
        try:
            await _update_mal_status(interaction.message, f"🔨 Banned — {detail}")
        except Exception as ex:
            print(f"[MALLOG] ban status update error: {ex!r}")


async def _update_mal_status(msg: discord.Message, status: str) -> None:
    view = discord.ui.LayoutView.from_message(msg, timeout=None)
    for item in view.walk_children():
        if isinstance(item, discord.ui.TextDisplay) and "**Status:**" in item.content:
            item.content = re.sub(r"\*\*Status:\*\* .+", f"**Status:** {status}", item.content)
            break
    await msg.edit(view=view)


class _MaliciousLogView(discord.ui.LayoutView):
    """Sent to MALICIOUS_LOG_CH when a script triggers a detection hit."""

    def __init__(self, file_url: str, fname: str,
                 user_str: str, uid: int, hits: list[str]) -> None:
        super().__init__(timeout=None)
        hit_lines = "\n".join(f"• {h}" for h in hits[:15])
        self.add_item(discord.ui.Container(
            discord.ui.TextDisplay(f"## {EMOJI_WARNING}  Malicious Script Detected"),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(
                f"**File:** `{fname}`\n"
                f"**User:** `{user_str}` (`{uid}`)\n\n"
                f"**Matched patterns:**\n{hit_lines}\n\n"
                f"**Status:** 🔴 Pending Review"
            ),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(f"-# {BOT_NAME}  •  {VERSION}"),
        ))
        self.add_item(discord.ui.ActionRow(
            discord.ui.Button(label="Download",   style=discord.ButtonStyle.link,    url=file_url),
            _MalSafeButton(uid),
            _MalBanButton(uid),
        ))


async def _log_malicious(
    user:    discord.User | discord.Member,
    fname:   str,
    content: bytes,
    hits:    list[str],
) -> None:
    """Upload the flagged script and post a review card to MALICIOUS_LOG_CH."""
    ch = bot.get_channel(MALICIOUS_LOG_CH)
    if ch is None:
        print(f"[MALLOG] channel {MALICIOUS_LOG_CH} not found")
        return
    try:
        storage_msg = await ch.send(
            file=discord.File(io.BytesIO(content), filename=fname)
        )
        file_url = storage_msg.attachments[0].url
        await storage_msg.edit(view=_MaliciousLogView(
            file_url=file_url,
            fname=fname,
            user_str=str(user),
            uid=user.id,
            hits=hits,
        ))
    except Exception as ex:
        print(f"[MALLOG] failed to post malicious log: {ex!r}")


async def _log_obf_error(
    user:       discord.User | discord.Member,
    fname:      str,
    content:    bytes,
    error_info: str,
    level_num:  int,
) -> None:
    """Upload the failed script and post a ComponentsV2 error card to ERROR_LOG_CH."""
    ch = bot.get_channel(ERROR_LOG_CH)
    if ch is None:
        return
    try:
        storage_msg = await ch.send(
            file=discord.File(io.BytesIO(content), filename=fname)
        )
        file_url = storage_msg.attachments[0].url
        await storage_msg.edit(view=_ErrorLogView(
            file_url=file_url,
            out_fname=fname,
            user_str=str(user),
            level_name=LEVEL_NAMES.get(level_num, str(level_num)),
            error_info=error_info,
        ))
    except Exception as ex:
        print(f"[ERRLOG] failed to post error log: {ex!r}")


# ──────────────────────────────────────────────────────────────────────────────
# UTILITIES — formatting, download, user helpers, presets, channel access
# ──────────────────────────────────────────────────────────────────────────────
def _today() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")

def _uptime() -> str:
    s = int(time.time() - START_TIME)
    h, r = divmod(s, 3600); m, s = divmod(r, 60)
    parts = [f"{h}h"] if h else []
    if m: parts.append(f"{m}m")
    parts.append(f"{s}s")
    return " ".join(parts)

def _fmt_bytes(n: int) -> str:
    if n >= 1 << 20: return f"{n/(1<<20):.2f} MB"
    if n >= 1 << 10: return f"{n/(1<<10):.1f} KB"
    return f"{n} B"

def _random_out_name() -> str:
    return "obfuscated-" + "".join(random.choices(string.ascii_letters + string.digits, k=20)) + ".lua"

def _preserve_out_name(fname: str, prefix: str = "obfuscated-") -> str:
    base = re.sub(r"[^A-Za-z0-9_.-]", "_", os.path.basename(fname))
    if not base.lower().endswith(".lua"):
        base += ".lua"
    return prefix + base

def _safe_name(s: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]", "_", s) or "user"

_CODE_BLOCK_RE = re.compile(r"```(?:lua|txt)?[ \t]*\n?([\s\S]*?)```", re.DOTALL)

def _extract_code_block(text: str) -> bytes | None:
    m = _CODE_BLOCK_RE.search(text)
    if m:
        code = m.group(1).strip()
        return code.encode("utf-8") if code else None
    return None

def _strip_code_fences(text: str) -> bytes:
    m = _CODE_BLOCK_RE.search(text)
    if m:
        return m.group(1).strip().encode("utf-8")
    return text.strip().encode("utf-8")

_ALLOWED_DOWNLOAD_HOSTS = (
    "cdn.discordapp.com",
    "media.discordapp.net",
    "attachments.discordapp.net",
)

def _download(url: str) -> bytes:
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != "https" or not any(
        parsed.netloc == h or parsed.netloc.endswith("." + h)
        for h in _ALLOWED_DOWNLOAD_HOSTS
    ):
        raise ValueError(f"Blocked non-Discord download URL: {parsed.netloc!r}")
    r = requests.get(url, timeout=DOWNLOAD_TIMEOUT)
    r.raise_for_status()
    return r.content

def is_premium(uid: int) -> bool:
    return uid == OWNER_ID or uid in whitelist or time.time() < user_data.get(uid, {}).get("premium_until", 0.0)

def on_cooldown(uid: int) -> float:
    return max(0.0, user_data.get(uid, {}).get("cooldown_until", 0.0) - time.time())

def daily_count(uid: int) -> int:
    ud = user_data.get(uid, {})
    return ud.get("count", 0) if ud.get("date") == _today() else 0

def effective_limit(uid: int) -> int:
    return 10**9 if uid == OWNER_ID else BASE_DAILY_LIMIT + user_data.get(uid, {}).get("bonus", 0)


_PRESET_LIMIT_FREE    = 3
_PRESET_LIMIT_PREMIUM = 10

def _preset_limit(uid: int) -> int:
    return _PRESET_LIMIT_PREMIUM if is_premium(uid) else _PRESET_LIMIT_FREE

def _preset_list(uid: int) -> list[dict]:
    conn = _db_conn()
    try:
        return [dict(r) for r in conn.execute(
            "SELECT name, level, expiration, preserve_name, layers, created_at FROM presets "
            "WHERE uid=? ORDER BY created_at", (uid,)
        ).fetchall()]
    finally:
        conn.close()

def _preset_get(uid: int, name: str) -> dict | None:
    conn = _db_conn()
    try:
        row = conn.execute(
            "SELECT name, level, expiration, preserve_name, layers FROM presets "
            "WHERE uid=? AND name=? COLLATE NOCASE", (uid, name)
        ).fetchone()
        return dict(row) if row else None
    finally:
        conn.close()

def _preset_count(uid: int) -> int:
    conn = _db_conn()
    try:
        return conn.execute("SELECT COUNT(*) FROM presets WHERE uid=?", (uid,)).fetchone()[0]
    finally:
        conn.close()

def _preset_save(uid: int, name: str, level: str, expiration: bool, preserve_name: bool, layers: str = "") -> None:
    _db_exec(
        "INSERT INTO presets(uid, name, level, expiration, preserve_name, layers, created_at) VALUES(?,?,?,?,?,?,?) "
        "ON CONFLICT(uid, name) DO UPDATE SET level=excluded.level, expiration=excluded.expiration, "
        "preserve_name=excluded.preserve_name, layers=excluded.layers, created_at=excluded.created_at",
        (uid, name, level, int(expiration), int(preserve_name), layers, _today()),
    )

def _preset_delete_one(uid: int, name: str) -> bool:
    conn = _db_conn()
    try:
        cur = conn.execute(
            "DELETE FROM presets WHERE uid=? AND name=? COLLATE NOCASE", (uid, name)
        )
        conn.commit()
        return cur.rowcount > 0
    finally:
        conn.close()


_VALID_LAYERS: set[str] = {"rename", "deadcode", "flatten", "fracture", "junk", "opaque", "shuffle"}
_LAYER_LABELS: dict[str, str] = {
    "rename":   "Variable Rename",
    "deadcode": "Dead Code Insertion",
    "flatten":  "Control Flow Flatten",
    "fracture": "Code Fracture",
    "junk":     "Junk Instructions",
    "opaque":   "Opaque Predicates",
    "shuffle":  "Block Shuffle",
}

def _parse_layers(raw: str | None) -> tuple[str, list[str]]:
    """Validate a comma-separated disabled-layers string.
    Returns (normalised_string, list_of_invalid_names).
    Normalised string is empty when nothing is disabled.
    """
    if not raw:
        return "", []
    parts   = [p.strip().lower() for p in raw.split(",") if p.strip()]
    invalid = [p for p in parts if p not in _VALID_LAYERS]
    valid   = list(dict.fromkeys(p for p in parts if p in _VALID_LAYERS))
    return ",".join(valid), invalid


def _channel_allowed(uid: int, channel_id: int | None) -> bool:
    if uid == OWNER_ID:
        return True
    if channel_id is None:
        return False
    if channel_id == 0:
        return True
    if channel_id in ALLOWED_BOT_CHANNELS:
        return True
    return False


async def _deny_channel(ctx) -> bool:
    if isinstance(ctx, discord.Interaction):
        if ctx.response.is_done():
            await ctx.followup.send(view=_warn("Wrong Channel", "Please use one of the allowed channels."), ephemeral=True)
        else:
            await ctx.response.send_message(view=_warn("Wrong Channel", "Please use one of the allowed channels."), ephemeral=True)
    else:
        await ctx.reply(view=_warn("Wrong Channel", "Please use one of the allowed channels."), mention_author=False)
    return True


async def _require_channel_access(user_id: int, channel_id: int | None, reply) -> bool:
    if channel_id == 0:
        return True
    if _channel_allowed(user_id, channel_id):
        return True
    try:
        await reply(view=_warn("Wrong Channel", "Please use one of the allowed channels."), ephemeral=True)
    except TypeError:
        await reply(view=_warn("Wrong Channel", "Please use one of the allowed channels."))
    return False


async def _require_message_channel_access(ctx) -> bool:
    return await _require_channel_access(ctx.author.id, 0 if ctx.channel.type is discord.ChannelType.private else ctx.channel.id, ctx.send)


async def _require_interaction_channel_access(interaction, reply) -> bool:
    channel_id = 0 if interaction.channel and interaction.channel.type is discord.ChannelType.private else interaction.channel_id
    return await _require_channel_access(interaction.user.id, channel_id, reply)

async def _ensure_user(uid: int) -> None:
    if uid not in user_data:
        user_data[uid] = {"uid": uid, "count": 0, "date": _today(), "cooldown_until": 0.0, "bonus": 0, "premium_until": 0.0, "gift_cooldown_until": 0.0, "verified": 0}

def is_verified(uid: int) -> bool:
    return uid == OWNER_ID or uid in verified

async def _record_success(uid: int) -> None:
    await _ensure_user(uid)
    ud = user_data[uid]
    if ud.get("date") != _today():
        ud["count"] = 0
        ud["date"]  = _today()
    ud["count"]          = ud.get("count", 0) + 1
    ud["cooldown_until"] = time.time() + COOLDOWN_SECS
    await _save_user(uid)

# ──────────────────────────────────────────────────────────────────────────────
# OBFUSCATION ENGINE — subprocess runner, darklua, do_obfuscate, error prettifier
# ──────────────────────────────────────────────────────────────────────────────
_LUA_MEM_LIMIT  = 512 * 1024 * 1024   # 512 MB virtual address space
_LUA_CPU_LIMIT  = OBFUSCATE_TIMEOUT + 30  # slightly above the Python timeout
_LUA_FILE_LIMIT = 32  * 1024 * 1024   # 32 MB max output file


def _subprocess_limits() -> None:
    """Applied via preexec_fn — runs inside the child process before exec."""
    try:
        resource.setrlimit(resource.RLIMIT_AS,    (_LUA_MEM_LIMIT,  _LUA_MEM_LIMIT))
        resource.setrlimit(resource.RLIMIT_CPU,   (_LUA_CPU_LIMIT,  _LUA_CPU_LIMIT))
        resource.setrlimit(resource.RLIMIT_FSIZE, (_LUA_FILE_LIMIT, _LUA_FILE_LIMIT))
    except Exception:
        pass  # non-fatal — Python timeout still guards us


def _run_once(in_path: str, out_path: str, level_num: int, disabled_layers: str = "") -> tuple[bool, str]:
    safe_env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin:/usr/local/bin"), "HOME": "/tmp"}
    cmd = [LUA_BIN, "obfuscate.lua", in_path, str(level_num)]
    if disabled_layers:
        cmd.append(disabled_layers)
    try:
        with open(out_path, "wb") as fh:
            res = subprocess.run(
                cmd,
                stdout=fh, stderr=subprocess.PIPE, env=safe_env,
                timeout=OBFUSCATE_TIMEOUT, shell=False,
                preexec_fn=_subprocess_limits,
            )
    except subprocess.TimeoutExpired:
        return False, f"Timed out after {OBFUSCATE_TIMEOUT}s."
    except FileNotFoundError:
        return False, "Obfuscator binary not found."
    except Exception as e:
        return False, f"Launch error: {e!r}"

    stderr = (res.stderr or b"").decode("utf-8", errors="replace").strip()
    if res.returncode != 0:
        return False, f"Exit `{res.returncode}`\n```\n{stderr or '(no output)'}\n```"

    try:
        sz = os.path.getsize(out_path)
    except OSError as e:
        return False, f"Stat error: {e!r}"

    if sz == 0:
        return False, f"Empty output.\n```\n{stderr or '(no output)'}\n```"
    return True, out_path


def obfuscate_file(in_path: str, out_path: str, level_num: int, disabled_layers: str = "") -> tuple[bool, str]:
    return _run_once(in_path, out_path, level_num, disabled_layers)


DARKLUA_TIMEOUT     = 30
_DARKLUA_FULL_CFG   = os.path.join(os.path.dirname(os.path.abspath(__file__)), "darklua_full.json")
_DARKLUA_RENAME_CFG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "darklua_rename.json")
_DARKLUA_CLEAN_CFG  = os.path.join(os.path.dirname(os.path.abspath(__file__)), "darklua_clean.json")
_DARKLUA_SHRINK_CFG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "darklua_shrink.json")

_DARKLUA_CFG_MAP = {
    "rename": _DARKLUA_RENAME_CFG,
    "clean":  _DARKLUA_CLEAN_CFG,
    "shrink": _DARKLUA_SHRINK_CFG,
    "full":   _DARKLUA_FULL_CFG,
}

def run_darklua(in_path: str, out_path: str, mode: str = "minify") -> tuple[bool, str]:
    """Run darklua on in_path → out_path. mode: minify | rename | clean | shrink | full."""
    safe_env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin:/usr/local/bin"), "HOME": "/tmp"}
    cfg = _DARKLUA_CFG_MAP.get(mode)
    if cfg:
        cmd = [DARKLUA_BIN, "process", "--config", cfg, in_path, out_path]
    else:
        cmd = [DARKLUA_BIN, "minify", in_path, out_path]
    try:
        res = subprocess.run(
            cmd,
            capture_output=True, text=True, env=safe_env,
            timeout=DARKLUA_TIMEOUT, shell=False,
            preexec_fn=_subprocess_limits,
        )
    except subprocess.TimeoutExpired:
        return False, f"Darklua timed out after {DARKLUA_TIMEOUT}s."
    except FileNotFoundError:
        return False, "Darklua binary not found on this server."
    except Exception as e:
        return False, f"Launch error: {e!r}"

    err_text = (res.stderr or res.stdout or "(no output)").strip()
    if res.returncode != 0:
        return False, err_text

    try:
        sz = os.path.getsize(out_path)
    except OSError as e:
        return False, f"Stat error: {e!r}"
    if sz == 0:
        return False, "Darklua produced an empty output."
    return True, out_path


def _prettify_obf_error(raw: str) -> str:
    """Turn raw obfuscator error text into a short, readable message for the user."""
    # ── Pre-subprocess errors (already short) ────────────────────────────────
    if "Timed out" in raw:
        return f"The script took too long to process (>{OBFUSCATE_TIMEOUT}s limit)."
    if not raw.startswith("Exit `"):
        return raw

    # ── Extract stderr from the fenced block ─────────────────────────────────
    m = re.search(r"```\n(.*?)\n```", raw, re.DOTALL)
    stderr = m.group(1).strip() if m else ""
    if not stderr or stderr == "(no output)":
        return "The obfuscator exited unexpectedly with no output."

    # First non-empty line carries the actual error message
    primary = next((ln for ln in stderr.splitlines() if ln.strip()), stderr)

    # Strip leading path prefixes that Lua prepends:
    #   "/nix/store/.../bin/lua: "  and  "./obfuscator/foo.lua:37: "
    primary = re.sub(r"^(?:/[^:]+:\s+|\.\/[^:]+:\d+:\s+)+", "", primary)

    # ── Classify and humanize ─────────────────────────────────────────────────
    # Parse / syntax errors
    pm = re.match(r"parse error\s+(?:near\s+\S+\s+)?(?:line\s+)?(\d+)[:\s]+(.+)", primary)
    if pm:
        line_no, detail = pm.group(1), pm.group(2).strip()
        if "expected" in detail and "eof" in detail:
            hint = "Something is missing — check for unclosed parentheses, brackets, or a missing `end`."
        elif "expected" in detail:
            hint = "Check for a typo or missing keyword near this line."
        else:
            hint = ""
        return (
            f"**Syntax error on line {line_no}**\n"
            f"> {detail}"
            + (f"\n\n{hint}" if hint else "")
        )

    if primary.startswith("parse error"):
        detail = primary[len("parse error"):].lstrip(": ").strip()
        return f"**Syntax error**\n> {detail}" if detail else "**Syntax error** in your script."

    # Runtime errors that surface during compilation
    if "attempt to" in primary:
        return f"**Internal compilation error**\n> {primary}"

    if "stack overflow" in primary.lower():
        return "**Stack overflow** — your script is too deeply nested to obfuscate."

    if "not enough memory" in primary.lower() or "out of memory" in primary.lower():
        return "**Out of memory** — your script may be too large or too complex."

    # Generic fallback: show just the cleaned first line (no nix paths, no stacktrace)
    return f"> {primary}" if primary else "An unknown error occurred."


async def do_obfuscate(
    user: discord.User | discord.Member,
    attachment: discord.Attachment | None,
    level_num: int,
    expiration: bool,
    send,
    dm_send,
    notify_send=None,
    usage_notify=None,
    raw_code: bytes | None = None,
    preserve_name: bool = False,
    disabled_layers: str = "",
) -> None:
    global files_obfuscated, files_failed

    if user.id != OWNER_ID and user.id in blacklist:
        await send(view=_err("Access Denied", "You are not permitted to use this bot."))
        return

    if user.id != OWNER_ID and not is_verified(user.id):
        await send(view=_err(
            "Verification Required",
            "You must verify your account before using the obfuscator.\n"
            "Run `/verify` in this server to activate your account.",
        ))
        return

    if _maintenance_mode and user.id != OWNER_ID:
        await send(view=_warn(
            "Maintenance Mode",
            "The obfuscator is temporarily offline for maintenance.\nPlease try again later.",
        ))
        return

    uid   = user.id
    fname = "code_block.lua" if raw_code is not None else (attachment.filename or "upload")
    _user_prem   = (uid == OWNER_ID or is_premium(uid))
    _size_limit  = MAX_INPUT_BYTES if _user_prem else FREE_MAX_BYTES

    if raw_code is None:
        if not fname.lower().endswith(ALLOWED_EXT):
            await send(view=_err("Unsupported File", f"`{fname}` — only `.lua` or `.txt` are supported."))
            return
        if attachment.size and attachment.size > _size_limit:
            _hint = "" if _user_prem else " Upgrade to Premium for a 2 MB limit."
            await send(view=_err("File Too Large", f"`{fname}` is {_fmt_bytes(attachment.size)}. Max {_fmt_bytes(_size_limit)}.{_hint}"))
            return
    else:
        if len(raw_code) > _size_limit:
            _hint = "" if _user_prem else " Upgrade to Premium for a 2 MB limit."
            await send(view=_err("Code Too Large", f"Code is {_fmt_bytes(len(raw_code))}. Max {_fmt_bytes(_size_limit)}.{_hint}"))
            return

    if uid != OWNER_ID and not is_premium(uid):
        rem = on_cooldown(uid)
        if rem > 0:
            cd_ts = int(user_data.get(uid, {}).get("cooldown_until", time.time() + rem))
            await send(view=_warn("Cooldown Active", f"You can obfuscate again <t:{cd_ts}:R>."))
            return
        if daily_count(uid) >= effective_limit(uid):
            midnight_ts = int((datetime.now(timezone.utc).replace(
                hour=0, minute=0, second=0, microsecond=0
            ) + timedelta(days=1)).timestamp())
            await send(view=_warn("Daily Limit Reached",
                f"You have used all **{effective_limit(uid)}** obfuscations for today.\nResets <t:{midnight_ts}:R> at <t:{midnight_ts}:t>."))
            return

    os.makedirs(UPLOADS_DIR,    exist_ok=True)
    os.makedirs(OBFUSCATED_DIR, exist_ok=True)

    _can_preserve = (uid == OWNER_ID or is_premium(uid))
    out_fname = _preserve_out_name(fname) if (preserve_name and _can_preserve) else _random_out_name()
    # Use a per-request random token instead of the UID so that concurrent
    # requests from the same user never collide on the same temp file.
    _req_token = secrets.token_hex(16)
    in_path   = os.path.join(UPLOADS_DIR,    f"obf_{_req_token}.lua")
    out_path  = os.path.join(OBFUSCATED_DIR, out_fname)

    if raw_code is not None:
        content = raw_code
    else:
        try:
            content = await asyncio.to_thread(_download, attachment.url)
        except Exception as e:
            await send(view=_err("Download Failed", f"`{e!r}`"))
            return

    # ── Malicious script check (skip for owner) ────────────────────────────────
    if uid != OWNER_ID:
        hits = _scan_malicious(content)
        if hits:
            print(f"[MALICIOUS] {user} — {hits}")
            # Auto-blacklist
            if uid not in blacklist:
                rec = {"uid": uid, "added_by": OWNER_ID, "added_at": _today()}
                _db_exec(
                    "INSERT INTO blacklist(uid, added_by, added_at) VALUES(?,?,?) "
                    "ON CONFLICT(uid) DO UPDATE SET added_by=excluded.added_by, added_at=excluded.added_at",
                    (uid, OWNER_ID, _today()),
                )
                blacklist[uid] = rec
            # Silent generic failure to user — no indication they were flagged
            await send(view=_err("Obfuscation Failed",
                "An error occurred while processing your script."))
            # Post review card to malicious log channel (fire-and-forget)
            asyncio.create_task(_log_malicious(user, fname, content, hits))
            return

    try:
        with open(in_path, "wb") as fh:
            fh.write(content)
    except OSError as e:
        await send(view=_err("Internal Error", f"Could not save upload: `{e!r}`"))
        return

    t0 = time.monotonic()
    ok, info = await asyncio.to_thread(obfuscate_file, in_path, out_path, level_num, disabled_layers)
    elapsed  = time.monotonic() - t0

    try:
        if os.path.exists(in_path): os.remove(in_path)
    except OSError as ex:
        print(f"[STORE] in_path delete error: {ex!r}")

    if not ok:
        files_failed += 1
        _db_exec(
            "INSERT INTO stats(key, value) VALUES('files_failed', 1) "
            "ON CONFLICT(key) DO UPDATE SET value=value+1"
        )
        try:
            if os.path.exists(out_path): os.remove(out_path)
        except OSError as ex:
            print(f"[STORE] out_path delete (fail) error: {ex!r}")
        print(f"[ERR] {user}: {info[:300]}")
        await send(view=_err("Obfuscation Failed", _prettify_obf_error(info)))
        asyncio.create_task(_log_obf_error(user, fname, content, info, level_num))
        return

    files_obfuscated += 1
    _db_exec(
        "INSERT INTO stats(key, value) VALUES('files_obfuscated', 1) "
        "ON CONFLICT(key) DO UPDATE SET value=value+1"
    )
    await _record_success(uid)

    in_sz  = len(content)
    out_sz = os.path.getsize(out_path)
    exp_ts = int(time.time() + TEMP_STORAGE_TTL)

    usage_left  = None
    success_msg = None

    if uid != OWNER_ID and not is_premium(uid):
        usage_left = max(0, effective_limit(uid) - daily_count(uid))

    def _delete_file(path: str) -> None:
        try:
            if os.path.exists(path): os.remove(path)
        except OSError as ex:
            print(f"[STORE] delete error: {ex!r}")

    # ── Upload file and get URL ────────────────────────────────────────────────
    file_url = "#"
    _expire_registered   = False
    _perm_storage_msg: discord.Message | None = None

    try:
        if expiration:
            temp = bot.get_channel(STORAGE_TEMP_CH)
            if temp:
                storage_msg = await temp.send(file=discord.File(out_path, filename=out_fname))
                file_url = storage_msg.attachments[0].url
                _expire_registered = True
        else:
            perm = bot.get_channel(STORAGE_PERM_CH)
            if perm:
                # Send file first to obtain attachments[0].url; the ComponentsV2
                # view is added in a second edit (after success_msg is known so
                # its ID can be baked into the Delete button's custom_id).
                storage_msg = await perm.send(file=discord.File(out_path, filename=out_fname))
                file_url = storage_msg.attachments[0].url
                _perm_storage_msg = storage_msg
    except Exception as ex:
        print(f"[STORE] upload error: {ex!r}")
    finally:
        _delete_file(out_path)

    # ── Build success and expired views ───────────────────────────────────────
    _base_lines = [
        f"`{fname}` has been successfully protected.",
        "",
        f"**Level:** {LEVEL_NAMES[level_num]}",
        f"**Processing Time:** {elapsed:.2f}s",
        f"**Input Size:** {_fmt_bytes(in_sz)}",
        f"**Output Size:** {_fmt_bytes(out_sz)}",
        "",
        "**Download:**",
    ]

    success_view = _ok("Obfuscation Complete", "\n".join([
        *_base_lines,
        f"**[__[Click Here]__]({file_url})**",
        *([ f"\nFile expires in <t:{exp_ts}:R>" ] if expiration else []),
    ]))

    expired_view = _ok("Obfuscation Complete", "\n".join([
        *_base_lines,
        "`File Expired`",
    ]))

    success_msg = await dm_send(view=success_view)

    # Edit the perm storage message now that we have success_msg.id to embed
    # in the Delete button's custom_id (makes it persistent across restarts).
    if _perm_storage_msg is not None and success_msg is not None:
        try:
            await _perm_storage_msg.edit(view=_PermStorageView(
                file_url=file_url,
                out_fname=out_fname,
                user_str=str(user),
                level_name=LEVEL_NAMES[level_num],
                success_msg_id=success_msg.id,
                success_ch_id=success_msg.channel.id,
            ))
        except Exception as ex:
            print(f"[STORE] perm embed edit error: {ex!r}")

    # Start expiry task now that success_msg is assigned
    if _expire_registered:
        async def _expire_task(m=storage_msg):
            await asyncio.sleep(TEMP_STORAGE_TTL)
            try: await m.delete()
            except Exception: pass
            if success_msg:
                try:
                    await success_msg.edit(view=expired_view)
                except Exception as ex:
                    print(f"[STORE] expire edit error: {ex!r}")
        asyncio.create_task(_expire_task())

    if notify_send is not None:
        try:
            await notify_send(view=_ok("Check your DMs", "I sent the result to your DMs."))
        except Exception:
            pass
    if usage_left is not None and usage_notify is not None:
        try:
            await usage_notify(f"-# Usage Left: {usage_left}")
        except Exception:
            pass


class _DarkluaObfButton(
    discord.ui.DynamicItem[discord.ui.Button],
    template=r"dlua_obf:(?P<ch_id>\d+):(?P<msg_id>\d+):(?P<uid>\d+)",
):
    def __init__(self, ch_id: int, msg_id: int, uid: int) -> None:
        super().__init__(discord.ui.Button(
            label="Obfuscate",
            style=discord.ButtonStyle.primary,
            custom_id=f"dlua_obf:{ch_id}:{msg_id}:{uid}",
        ))
        self.ch_id  = ch_id
        self.msg_id = msg_id
        self.uid    = uid

    @classmethod
    async def from_custom_id(cls, interaction, item, match) -> "_DarkluaObfButton":
        return cls(int(match["ch_id"]), int(match["msg_id"]), int(match["uid"]))

    async def callback(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != self.uid and interaction.user.id != OWNER_ID:
            await interaction.response.send_message(
                view=_err("Permission Denied", "Only the user who ran darklua can obfuscate this file."),
                ephemeral=True,
            )
            return

        await interaction.response.defer(thinking=True)

        try:
            ch  = bot.get_channel(self.ch_id) or await bot.fetch_channel(self.ch_id)
            msg = await ch.fetch_message(self.msg_id)
            file_url = msg.attachments[0].url if msg.attachments else None
        except Exception:
            await interaction.followup.send(
                view=_err("File Expired", "The darklua output has expired or been deleted. Please re-run `.darklua`."),
                ephemeral=True,
            )
            return

        if not file_url:
            await interaction.followup.send(
                view=_err("No File", "Could not locate the processed file."), ephemeral=True)
            return

        try:
            raw = await asyncio.to_thread(_download, file_url)
        except Exception as ex:
            await interaction.followup.send(
                view=_err("Download Failed", f"`{ex!r}`"), ephemeral=True)
            return

        os.makedirs(UPLOADS_DIR,    exist_ok=True)
        os.makedirs(OBFUSCATED_DIR, exist_ok=True)
        # Per-request random token prevents concurrent-request file collisions.
        in_path   = os.path.join(UPLOADS_DIR,    f"dluaobf_{secrets.token_hex(12)}.lua")
        out_fname = _random_out_name()
        out_path  = os.path.join(OBFUSCATED_DIR, out_fname)

        try:
            with open(in_path, "wb") as fh:
                fh.write(raw)
        except OSError as ex:
            await interaction.followup.send(
                view=_err("Internal Error", f"Could not save file: `{ex!r}`"), ephemeral=True)
            return

        t0 = time.monotonic()
        ok, info = await asyncio.to_thread(obfuscate_file, in_path, out_path, 1)
        elapsed  = time.monotonic() - t0

        try:
            if os.path.exists(in_path): os.remove(in_path)
        except OSError: pass

        if not ok:
            try:
                if os.path.exists(out_path): os.remove(out_path)
            except OSError: pass
            await interaction.followup.send(
                view=_err("Obfuscation Failed", _prettify_obf_error(info)), ephemeral=True)
            return

        out_sz  = os.path.getsize(out_path)
        obf_url = "#"
        exp_ts  = int(time.time() + TEMP_STORAGE_TTL)

        try:
            temp_ch = bot.get_channel(DARKLUA_STORAGE_TEMP_CH)
            if temp_ch:
                sm = await temp_ch.send(file=discord.File(out_path, filename=out_fname))
                obf_url = sm.attachments[0].url
                async def _expire(m=sm):
                    await asyncio.sleep(TEMP_STORAGE_TTL)
                    try: await m.delete()
                    except Exception: pass
                asyncio.create_task(_expire())
        except Exception as ex:
            print(f"[DLUA] obf button upload error: {ex!r}")
        finally:
            try:
                if os.path.exists(out_path): os.remove(out_path)
            except OSError: pass

        await interaction.followup.send(
            view=_ok("Obfuscation Complete",
                f"**[__[Click Here]__]({obf_url})**\n\n"
                f"**Processing Time:** {elapsed:.2f}s\n"
                f"**Output Size:** {_fmt_bytes(out_sz)}\n"
                f"File expires in <t:{exp_ts}:R>"),
            ephemeral=True,
        )


class _DarkluaResultView(discord.ui.LayoutView):
    """Success card shown after darklua processing — Download + Obfuscate buttons."""

    def __init__(
        self,
        dl_url:    str,
        fname:     str,
        in_sz:     int,
        out_sz:    int,
        elapsed:   float,
        ch_id:     int,
        msg_id:    int,
        uid:       int,
        exp_ts:    int,
        permanent: bool = False,
        mode:      str  = "minify",
    ) -> None:
        super().__init__(timeout=None)
        reduction   = max(0.0, (1.0 - out_sz / max(in_sz, 1)) * 100)
        mode_label  = "minified and renamed" if mode == "full" else "minified"
        expiry_line = (
            "Stored permanently — no expiry."
            if permanent else
            f"File expires <t:{exp_ts}:R>."
        )

        self.add_item(discord.ui.Container(
            discord.ui.TextDisplay(f"## {EMOJI_OK}  Darklua Complete"),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(
                f"`{fname}` has been {mode_label} with darklua.\n\n"
                f"**Processing Time:** {elapsed:.2f}s\n"
                f"**Input Size:** {_fmt_bytes(in_sz)}\n"
                f"**Output Size:** {_fmt_bytes(out_sz)}\n"
                f"**Size Reduction:** {reduction:.1f}%\n\n"
                f"{expiry_line}\n"
                f"Click **Obfuscate** to protect it, or **Download** to save it as-is."
            ),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(f"-# {BOT_NAME}  •  {VERSION}"),
        ))

        dl_btn   = discord.ui.Button(label="Download", style=discord.ButtonStyle.link, url=dl_url)
        obf_item = _DarkluaObfButton(ch_id, msg_id, uid)
        self.add_item(discord.ui.ActionRow(dl_btn, obf_item))


def owner_only():
    async def predicate(ctx):
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "This command is restricted to the bot owner."))
            return False
        return True
    return commands.check(predicate)


async def _create_key(uid: int, duration_days: int, max_uses: int = 1, no_expire: bool = False) -> dict:
    key_str = "-".join("".join(random.choices("0123456789ABCDEF", k=4)) for _ in range(4))
    expires = 0 if no_expire else int(time.time() + duration_days * 86400)
    rec = {
        "key": key_str, "duration_days": duration_days, "issued_by": uid,
        "issued_at": _today(), "expires": expires,
        "max_uses": max_uses, "use_count": 0, "redeemed_by": None,
    }
    _db_exec(
        "INSERT INTO keys(key, duration_days, issued_by, issued_at, expires, max_uses, use_count, redeemed_by) VALUES(?,?,?,?,?,?,?,?)",
        (key_str, duration_days, uid, _today(), expires, max_uses, 0, None),
    )
    keys_db[key_str] = rec
    return rec


# ──────────────────────────────────────────────────────────────────────────────
# SESSION DB — OAuth session create / get / delete
# ──────────────────────────────────────────────────────────────────────────────
_SESSION_TTL = 7 * 24 * 3600  # 7 days

def _db_create_session(uid: int, username: str, avatar: str) -> str:
    import secrets as _sec
    session_id = _sec.token_hex(32)
    now = time.time()
    _db_exec(
        "INSERT OR REPLACE INTO sessions(session_id, uid, username, avatar, created_at, expires_at) VALUES(?,?,?,?,?,?)",
        (session_id, uid, username, avatar, now, now + _SESSION_TTL),
    )
    return session_id

def _db_get_session(session_id: str):
    conn = _db_conn()
    try:
        row = conn.execute(
            "SELECT uid, username, avatar, expires_at FROM sessions WHERE session_id=?",
            (session_id,),
        ).fetchone()
        if row and row["expires_at"] > time.time():
            return {
                "uid":      int(row["uid"]),
                "username": row["username"] or "",
                "avatar":   row["avatar"] or "",
                "expires_at": row["expires_at"],
            }
        return None
    finally:
        conn.close()

def _db_delete_session(session_id: str) -> None:
    _db_exec("DELETE FROM sessions WHERE session_id=?", (session_id,))


def _delete_user_data(uid: int, clear_moderation_lists: bool = False) -> dict[str, int]:
    """Delete all stored records for a single Discord user ID across DB and memory."""
    summary = {
        "user_data": 0,
        "presets": 0,
        "api_tokens": 0,
        "sessions": 0,
        "keys_unlinked": 0,
        "whitelist": 0,
        "blacklist": 0,
    }
    conn = _db_conn()
    try:
        summary["user_data"] = conn.execute("DELETE FROM user_data WHERE uid=?", (uid,)).rowcount or 0
        summary["presets"] = conn.execute("DELETE FROM presets WHERE uid=?", (uid,)).rowcount or 0
        summary["api_tokens"] = conn.execute("DELETE FROM api_tokens WHERE uid=?", (uid,)).rowcount or 0
        summary["sessions"] = conn.execute("DELETE FROM sessions WHERE uid=?", (uid,)).rowcount or 0
        summary["keys_unlinked"] = conn.execute(
            "UPDATE keys SET redeemed_by=NULL WHERE redeemed_by=?", (uid,)
        ).rowcount or 0
        if clear_moderation_lists:
            summary["whitelist"] = conn.execute("DELETE FROM whitelist WHERE uid=?", (uid,)).rowcount or 0
            summary["blacklist"] = conn.execute("DELETE FROM blacklist WHERE uid=?", (uid,)).rowcount or 0
        conn.commit()
    finally:
        conn.close()

    if user_data.pop(uid, None) is not None and summary["user_data"] == 0:
        summary["user_data"] = 1
    verified.discard(uid)
    _expiry_notified.pop(uid, None)

    for tok in [t for t, entry in api_tokens.items() if int(entry.get("uid", 0)) == uid]:
        api_tokens.pop(tok, None)
        if summary["api_tokens"] == 0:
            summary["api_tokens"] += 1

    for rec in keys_db.values():
        if rec.get("redeemed_by") == uid:
            rec["redeemed_by"] = None

    if clear_moderation_lists:
        if whitelist.pop(uid, None) is not None and summary["whitelist"] == 0:
            summary["whitelist"] = 1
        if blacklist.pop(uid, None) is not None and summary["blacklist"] == 0:
            summary["blacklist"] = 1

    return summary


# ──────────────────────────────────────────────────────────────────────────────
# INCIDENT DB — status-page incident CRUD
# ──────────────────────────────────────────────────────────────────────────────
def _get_incidents_from_db(limit: int = 20) -> list:
    conn = _db_conn()
    try:
        rows = conn.execute(
            "SELECT id, title, body, severity, status, created_at, updated_at, resolved_at "
            "FROM incidents ORDER BY created_at DESC LIMIT ?",
            (limit,),
        ).fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


def _add_incident_to_db(title: str, body: str, severity: str = "info") -> int:
    now = time.time()
    conn = _db_conn()
    try:
        # Generate a unique 6-digit random incident ID
        for _ in range(20):
            iid = random.randint(100000, 999999)
            if not conn.execute("SELECT 1 FROM incidents WHERE id=?", (iid,)).fetchone():
                break
        conn.execute(
            "INSERT INTO incidents(id, title, body, severity, status, created_at, updated_at) "
            "VALUES(?,?,?,?,?,?,?)",
            (iid, title, body, severity, "investigating", now, now),
        )
        conn.commit()
        return iid
    finally:
        conn.close()


def _update_incident_in_db(incident_id: int, status: str | None = None, body: str | None = None) -> None:
    now = time.time()
    conn = _db_conn()
    try:
        sets, params = ["updated_at=?"], [now]
        if status:
            sets.append("status=?")
            params.append(status)
            if status == "resolved":
                sets.append("resolved_at=?")
                params.append(now)
        if body:
            sets.append("body=?")
            params.append(body)
        params.append(incident_id)
        conn.execute(f"UPDATE incidents SET {', '.join(sets)} WHERE id=?", params)
        conn.commit()
    finally:
        conn.close()


# ──────────────────────────────────────────────────────────────────────────────
# EVENTS & TASKS — on_ready, on_message, on_command_error, background loops
# ──────────────────────────────────────────────────────────────────────────────
@bot.event
async def on_ready():
    _db_init()
    await _refresh_runtime_state()
    try:
        synced = await bot.tree.sync()
        names = ", ".join(sorted(c.name for c in synced))
        print(f"[SLASH] Synced {len(synced)} slash commands: {names}")
    except Exception as ex:
        print(f"[SLASH] Sync failed: {ex!r}")
    if _maintenance_mode:
        if _rotate_status.is_running():
            _rotate_status.cancel()
        await bot.change_presence(
            status=discord.Status.dnd,
            activity=discord.Activity(
                type=discord.ActivityType.playing,
                name="🔧 Under Maintenance",
            ),
        )
        print("[MAINTENANCE] Restored maintenance mode from DB — bot is DND")
    else:
        if not _rotate_status.is_running():
            _rotate_status.start()
    if not _premium_expiry_check.is_running():
        _premium_expiry_check.start()
    print(f"[INFO] {bot.user}  |  {BOT_NAME} {VERSION}  |  {round(bot.latency*1000)} ms  |  emojis={_BOT_ENV}")


@tasks.loop(hours=1)
async def _premium_expiry_check():
    """DM users whose premium expires within the next 24 hours (once per expiry period)."""
    now = time.time()
    window = now + 86400  # 24 hours ahead
    for uid, ud in list(user_data.items()):
        premium_until = float(ud.get("premium_until", 0.0))
        if premium_until <= 0:
            continue
        if premium_until <= now:
            _expiry_notified.pop(uid, None)
            continue
        if premium_until > window:
            continue
        if _expiry_notified.get(uid) == premium_until:
            continue
        _expiry_notified[uid] = premium_until
        try:
            user_obj = await bot.fetch_user(uid)
            hrs = max(1, int((premium_until - now) / 3600))
            await user_obj.send(view=_warn(
                "Premium Expiring Soon",
                f"Your **{BOT_NAME}** premium expires <t:{int(premium_until)}:R> "
                f"(~{hrs}h from now).\n\n"
                "Use `.redeem <key>` to renew before it runs out.",
            ))
            print(f"[EXPIRY] Notified {uid} — premium expires in ~{hrs}h")
        except Exception as ex:
            print(f"[EXPIRY] Could not DM {uid}: {ex!r}")


@tasks.loop(seconds=10)
async def _rotate_status():
    try:
        await bot.change_presence(
            status=discord.Status.online,
            activity=discord.Activity(type=discord.ActivityType.watching, name=next(_status_msgs)),
        )
    except Exception as ex:
        print(f"[WARN] presence: {ex!r}")


@bot.event
async def on_command_error(ctx, error):
    if isinstance(error, commands.MissingRequiredArgument):
        usage_hints = {
            "obf":           ".obf [true/false] — attach a `.lua`/`.txt` file or paste a code block",
            "redeem":        ".redeem <KEY> — e.g. `.redeem ABCD-1234-ABCD-1234`",
            "genkey":        ".genkey [days] [uses] [no_expire]",
            "revokekey":     ".revokekey <KEY> — e.g. `.revokekey ABCD-1234-ABCD-1234`",
            "gift":          ".gift <@user> <credits>",
            "whitelist":     ".whitelist <@user> [role]",
            "unwhitelist":   ".unwhitelist <@user>",
            "blacklist":     ".blacklist <@user>",
            "unblacklist":   ".unblacklist <@user>",
            "checkuser":     ".checkuser <@user>",
            "deleteuser":    ".deleteuser <@user | user_id>",
        }
        name = ctx.command.name if ctx.command else ""
        hint = usage_hints.get(name, f".{name} — see `.help` for usage")
        await ctx.reply(
            mention_author=False,
            view=_err("Missing Argument", f"**Usage:** `{hint}`"),
        )
        return
    if isinstance(error, commands.CommandNotFound):
        return
    if isinstance(error, commands.CheckFailure):
        return
    print(f"[CMD ERR] {ctx.command}: {error!r}")


@bot.event
async def on_message(message: discord.Message):
    if message.author.bot:
        return
    is_dm = message.channel.type is discord.ChannelType.private
    if not is_dm and message.author.id != OWNER_ID and message.channel and message.channel.id not in ALLOWED_BOT_CHANNELS:
        return
    if message.author.id != OWNER_ID and message.author.id in blacklist:
        content = message.content.lstrip()
        if content.startswith(".") or content.startswith("!"):
            await message.reply(view=_err("Access Denied", "You are not permitted to use this bot."), mention_author=False)
            return
    await bot.process_commands(message)


# ──────────────────────────────────────────────────────────────────────────────
# LOAD COMMANDS — import and register cogs from commands/
# ──────────────────────────────────────────────────────────────────────────────
# Make this module importable as "bot" (it runs as __main__), so that cog files
# can do `from bot import X` without triggering a second execution of this file.
import sys as _sys
_sys.modules.setdefault("bot", _sys.modules["__main__"])

from commands.general   import GeneralCog
from commands.admin     import AdminCog
from commands.obfuscate import ObfuscateCog
from commands.incidents import IncidentsCog, _incident_group
from commands.presets   import PresetsCog, _preset_group


async def _setup_hook() -> None:
    bot.add_dynamic_items(
        _PermDeleteButton,
        _ErrResolveButton, _ErrNoWorkButton, _ErrReobfButton,
        _MalSafeButton, _MalBanButton,
        _DarkluaObfButton,
    )
    await bot.add_cog(GeneralCog(bot))
    await bot.add_cog(AdminCog(bot))
    await bot.add_cog(ObfuscateCog(bot))
    await bot.add_cog(IncidentsCog(bot))
    await bot.add_cog(PresetsCog(bot))
    bot.tree.add_command(_incident_group)
    bot.tree.add_command(_preset_group)


bot.setup_hook = _setup_hook

# ──────────────────────────────────────────────────────────────────────────────
# API SERVER — FastAPI + uvicorn (REST endpoints and Discord OAuth)
# ──────────────────────────────────────────────────────────────────────────────
def _start_api_server() -> None:
    import threading
    import api as api_mod
    import uvicorn

    api_mod.init(
        user_data         = user_data,
        whitelist         = whitelist,
        blacklist         = blacklist,
        api_tokens        = api_tokens,
        db_exec           = _db_exec,
        obfuscate_file_fn = obfuscate_file,
        darklua_fn        = run_darklua,
        owner_id          = OWNER_ID,
        get_maintenance   = lambda: _maintenance_mode,
        get_stats         = lambda: (files_obfuscated, files_failed),
        inc_stats         = lambda ok: _inc_web_stat(ok),
        session_create    = _db_create_session,
        session_get       = _db_get_session,
        session_delete    = _db_delete_session,
        is_verified       = is_verified,
        get_bot_latency   = lambda: round(bot.latency * 1000, 1),
        get_incidents     = _get_incidents_from_db,
        keys_db           = keys_db,
        preset_list       = _preset_list,
        preset_get        = _preset_get,
        preset_count      = _preset_count,
        preset_save       = _preset_save,
        preset_delete     = _preset_delete_one,
        preset_limit      = _preset_limit,
        delete_user_data  = _delete_user_data,
    )

    port = int(os.environ.get("PORT", "8080"))

    cfg = uvicorn.Config(
        api_mod.app,
        host      = "0.0.0.0",
        port      = port,
        log_level = "warning",
        loop      = "asyncio",
    )
    server = uvicorn.Server(cfg)
    threading.Thread(target=server.run, daemon=True).start()
    print(f"[API] REST API listening on :{port}")


_start_api_server()

# ──────────────────────────────────────────────────────────────────────────────
# ENTRY POINT
# ──────────────────────────────────────────────────────────────────────────────
bot.run(TOKEN)
