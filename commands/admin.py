"""Admin commands (owner only): key management, user management, maintenance, gift, whitelist/blacklist, reset."""

from __future__ import annotations

import asyncio
import time

import discord
from discord.ext import commands
from discord import app_commands

import bot as _bot
from bot import (
    # constants
    OWNER_ID, BOT_NAME, BASE_DAILY_LIMIT,
    EMOJI_WARNING,
    # state dicts (mutations propagate fine via shared dict reference)
    whitelist, blacklist, user_data, keys_db, api_tokens, verified,
    # DB helpers
    _db_exec, _db_conn, _delete_user_data,
    # UI helpers
    _ok, _err, _embed, _warn,
    # user helpers
    is_premium, on_cooldown, daily_count, effective_limit,
    _ensure_user, _save_user, _today,
    _require_message_channel_access, _require_channel_access,
    # key helper
    _create_key,
    # task (same object reference — .cancel()/.start() work)
    _rotate_status,
)

GIFT_COOLDOWN_SECS = 43200  # 12 hours


class AdminCog(commands.Cog):
    def __init__(self, bot: commands.Bot) -> None:
        self.bot = bot

    # ── /genkey ────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="genkey", description="Generate a premium key (owner only)")
    @app_commands.describe(
        duration_days="Days of premium the key grants",
        max_uses="How many users can redeem this key",
        no_expire="Key never expires",
    )
    async def slash_genkey(
        self, ctx: commands.Context,
        duration_days: int = 30,
        max_uses: int = 1,
        no_expire: bool = False,
    ) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        rec = await _create_key(ctx.author.id, duration_days, max_uses=max_uses, no_expire=no_expire)
        await ctx.reply(
            mention_author=False,
            view=_ok("Key Generated", f"||`{rec['key']}`||", fields=[
                ("Duration",    f"{duration_days} days premium"),
                ("Max Uses",    "Unlimited" if max_uses <= 0 else str(max_uses)),
                ("Key Expires", "Never" if no_expire else f"<t:{rec['expires']}:R>"),
            ]),
            ephemeral=True,
        )

    # ── /listkeys ──────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="listkeys", description="List all premium keys (owner only)")
    async def slash_listkeys(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        if not keys_db:
            await ctx.reply(mention_author=False, view=_embed("Keys", "No keys found."))
            return
        lines = []
        for key, rec in keys_db.items():
            expires = "Never" if not rec.get("expires") else f"<t:{rec['expires']}:R>"
            uses = f"{rec.get('use_count', 0)}/{rec.get('max_uses', 1)}"
            status = "redeemed" if rec.get("redeemed_by") else "active"
            lines.append(f"`{key}` • {status} • uses {uses} • expires {expires}")
        await ctx.reply(mention_author=False, view=_embed("Keys", "\n".join(lines[:20])), ephemeral=True)

    # ── /revokekey ─────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="revokekey", description="Revoke and delete a premium key (owner only)")
    @app_commands.describe(key="The key to revoke (format: XXXX-XXXX-XXXX-XXXX)")
    async def slash_revokekey(self, ctx: commands.Context, key: str) -> None:
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        key = key.upper().strip()
        rec = keys_db.get(key)
        if not rec:
            await ctx.reply(mention_author=False, view=_err("Not Found", f"Key `{key}` does not exist."), ephemeral=True)
            return
        use_count = rec.get("use_count", 0)
        max_uses  = rec.get("max_uses", 1)
        redeemed  = rec.get("redeemed_by")
        keys_db.pop(key)
        _db_exec("DELETE FROM keys WHERE key=?", (key,))
        detail = f"Uses: {use_count}/{max_uses}"
        if redeemed:
            detail += f" · Redeemed by <@{redeemed}>"
        await ctx.reply(mention_author=False, view=_ok("Key Revoked", f"`{key}` has been deleted.\n{detail}"), ephemeral=True)

    # ── /checkuser ─────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="checkuser", description="Show full DB profile for any user (owner only)")
    @app_commands.describe(member="User to inspect")
    async def slash_checkuser(self, ctx: commands.Context, member: discord.Member) -> None:
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        uid = member.id
        await _ensure_user(uid)
        ud = user_data.get(uid, {})

        premium_until = float(ud.get("premium_until", 0.0))
        now = time.time()
        prem_str = (
            "Permanent (whitelist)" if uid in whitelist
            else (f"<t:{int(premium_until)}:R>" if premium_until > now else "No")
        )
        cd = float(ud.get("cooldown_until", 0.0))
        cd_str = f"<t:{int(cd)}:R>" if cd > now else "Ready"
        gift_cd = float(ud.get("gift_cooldown_until", 0.0))
        gift_cd_str = f"<t:{int(gift_cd)}:R>" if gift_cd > now else "Ready"
        bonus = int(ud.get("bonus", 0))
        limit = effective_limit(uid)
        count = daily_count(uid)

        await ctx.reply(
            mention_author=False,
            view=_embed(
                f"User Info — {member}",
                fields=[
                    ("Identity",  f"<@{uid}> (`{uid}`)"),
                    ("Status", (
                        f"**Premium** — {prem_str}\n"
                        f"**Whitelist** — {'Yes' if uid in whitelist else 'No'}\n"
                        f"**Blacklist** — {'Yes' if uid in blacklist else 'No'}"
                    )),
                    ("Usage", (
                        f"**Today** — {count}/{limit}\n"
                        f"**Bonus credits** — {bonus}\n"
                        f"**Obf cooldown** — {cd_str}\n"
                        f"**Gift cooldown** — {gift_cd_str}"
                    )),
                ],
                thumbnail_url=member.display_avatar.url,
            ),
            ephemeral=True,
        )

    # ── /userlist ──────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="userlist", description="List all tracked users (owner only)")
    async def slash_userlist(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        if not user_data:
            await ctx.reply(mention_author=False, view=_embed("Users", "No users tracked yet."), ephemeral=True)
            return
        now = time.time()
        lines = []
        for uid, ud in list(user_data.items())[:20]:
            prem = uid in whitelist or float(ud.get("premium_until", 0)) > now
            tag  = "⭐" if prem else ""
            lines.append(f"{tag} <@{uid}> — {daily_count(uid)} today")
        await ctx.reply(mention_author=False, view=_embed(f"Users ({len(user_data)} total)", "\n".join(lines)), ephemeral=True)

    # ── .maintenance ───────────────────────────────────────────────────────────
    @commands.hybrid_command(name="maintenance", description="Toggle maintenance mode (owner only)")
    @app_commands.describe(state="on or off")
    async def cmd_maintenance(self, ctx: commands.Context, state: str) -> None:
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        state = state.strip().lower()
        if state in ("on", "1", "true", "yes"):
            if _bot._maintenance_mode:
                await ctx.reply(mention_author=False, view=_warn(
                    "Already in Maintenance",
                    "Maintenance mode is **already enabled**.\nUse `.maintenance off` to bring it back online.",
                ), ephemeral=True)
                return
            _bot._maintenance_mode = True
            _db_exec(
                "INSERT INTO stats(key, value) VALUES('maintenance_mode', 1) "
                "ON CONFLICT(key) DO UPDATE SET value=1"
            )
            if _rotate_status.is_running():
                _rotate_status.cancel()
            await self.bot.change_presence(
                status=discord.Status.dnd,
                activity=discord.Activity(
                    type=discord.ActivityType.playing,
                    name="🔧 Under Maintenance",
                ),
            )
            await ctx.reply(mention_author=False, view=_warn(
                "Maintenance Mode Enabled",
                "The obfuscator is now **offline**.\n"
                "All obfuscation requests will be blocked with a maintenance notice.\n"
                "Use `.maintenance off` to bring it back online.",
            ))
        elif state in ("off", "0", "false", "no"):
            if not _bot._maintenance_mode:
                await ctx.reply(mention_author=False, view=_warn(
                    "Already Online",
                    "Maintenance mode is **already disabled**.\nThe bot is currently online.",
                ), ephemeral=True)
                return
            _bot._maintenance_mode = False
            _db_exec(
                "INSERT INTO stats(key, value) VALUES('maintenance_mode', 0) "
                "ON CONFLICT(key) DO UPDATE SET value=0"
            )
            if not _rotate_status.is_running():
                _rotate_status.start()
            await ctx.reply(mention_author=False, view=_ok(
                "Maintenance Mode Disabled",
                "The obfuscator is back **online**.\nUsers can obfuscate again.",
            ))
        else:
            await ctx.reply(mention_author=False, view=_err(
                "Invalid State",
                "Use `.maintenance on` or `.maintenance off`.",
            ), ephemeral=True)

    # ── /gift ──────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="gift", description="Gift extra daily uses to a user (owner or premium)")
    @app_commands.describe(member="User to gift credits to", credits="Extra daily uses")
    async def slash_gift(self, ctx: commands.Context, member: discord.Member, credits: int) -> None:
        if not await _require_message_channel_access(ctx):
            return
        caller = ctx.author.id
        if caller != OWNER_ID and not is_premium(caller):
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "This command requires premium."), ephemeral=True)
            return
        if caller != OWNER_ID:
            await _ensure_user(caller)
            gift_cd_until = user_data[caller].get("gift_cooldown_until", 0.0)
            remaining = gift_cd_until - time.time()
            if remaining > 0:
                h, r = divmod(int(remaining), 3600)
                m, s = divmod(r, 60)
                label = f"{h}h {m}m {s}s" if h else (f"{m}m {s}s" if m else f"{s}s")
                await ctx.reply(mention_author=False, view=_warn("Cooldown Active", f"You can use `/gift` again in **{label}**."), ephemeral=True)
                return
        if credits < 1:
            await ctx.reply(mention_author=False, view=_err("Invalid Amount", "Credits must be at least 1."), ephemeral=True)
            return
        uid = member.id
        await _ensure_user(uid)
        user_data[uid]["bonus"] = user_data[uid].get("bonus", 0) + credits
        await _save_user(uid)
        if caller != OWNER_ID:
            user_data[caller]["gift_cooldown_until"] = time.time() + GIFT_COOLDOWN_SECS
            await _save_user(caller)
        total = BASE_DAILY_LIMIT + user_data[uid]["bonus"]
        await ctx.reply(
            mention_author=False,
            view=_ok("Credits Gifted", f"Gave **{credits}** extra daily uses to {member.mention}.\nNew daily limit: **{total}**."),
            ephemeral=True,
        )

    # ── /listblacklist ─────────────────────────────────────────────────────────
    @commands.hybrid_command(name="listblacklist", description="List blacklisted users (owner only)")
    async def slash_listblacklist(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        if not blacklist:
            await ctx.reply(mention_author=False, view=_embed("Blacklist", "No blacklisted users."))
            return
        lines = [f"<@{uid}> (`{uid}`)" for uid in blacklist.keys()]
        await ctx.reply(mention_author=False, view=_embed("Blacklist", "\n".join(lines[:20])), ephemeral=True)

    # ── /listwhitelist ─────────────────────────────────────────────────────────
    @commands.hybrid_command(name="listwhitelist", description="List whitelisted users (owner only)")
    async def slash_listwhitelist(self, ctx: commands.Context) -> None:
        is_dm = ctx.channel.type is discord.ChannelType.private
        if not await _require_channel_access(ctx.author.id, 0 if is_dm else ctx.channel.id, ctx.send):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        if not whitelist:
            await ctx.reply(mention_author=False, view=_embed("Whitelist", "No whitelisted users."))
            return
        lines = []
        for uid, rec in whitelist.items():
            role_id = rec.get("role_id")
            role_text = f" • role <@&{role_id}>" if role_id else ""
            lines.append(f"<@{uid}> (`{uid}`){role_text}")
        await ctx.reply(mention_author=False, view=_embed("Whitelist", "\n".join(lines[:20])), ephemeral=True)

    # ── /whitelist ─────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="whitelist", description="Whitelist a user and optionally assign a role")
    @app_commands.describe(member="User to whitelist", role="Optional role to assign")
    async def slash_whitelist(self, ctx: commands.Context, member: discord.Member, role: discord.Role | None = None) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        uid = member.id
        if uid in whitelist or uid == OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Already Whitelisted", f"{member.mention} is already whitelisted."), ephemeral=True)
            return
        blacklist.pop(uid, None)
        role_id = role.id if role else None
        rec = {"uid": uid, "added_by": ctx.author.id, "added_at": _today(), "role_id": role_id}
        _db_exec(
            "INSERT INTO whitelist(uid, added_by, added_at, role_id) VALUES(?,?,?,?) "
            "ON CONFLICT(uid) DO UPDATE SET added_by=excluded.added_by, added_at=excluded.added_at, role_id=excluded.role_id",
            (uid, ctx.author.id, _today(), role_id),
        )
        _db_exec("DELETE FROM blacklist WHERE uid=?", (uid,))
        whitelist[uid] = rec
        if role:
            try:
                await member.add_roles(role, reason=f"Whitelisted by {ctx.author}")
            except Exception as ex:
                await ctx.reply(mention_author=False, view=_err("Role Error", f"Could not assign {role.mention}: `{ex!r}`"), ephemeral=True)
                return
        await ctx.reply(mention_author=False, view=_ok("Whitelisted", f"{member.mention} has been whitelisted."), ephemeral=True)

    # ── /blacklist ─────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="blacklist", description="Blacklist a user")
    @app_commands.describe(member="User to blacklist")
    async def slash_blacklist(self, ctx: commands.Context, member: discord.Member) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        uid = member.id
        if uid in blacklist or uid == OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Already Blacklisted", f"{member.mention} is already blacklisted."), ephemeral=True)
            return
        whitelist.pop(uid, None)
        rec = {"uid": uid, "added_by": ctx.author.id, "added_at": _today()}
        _db_exec(
            "INSERT INTO blacklist(uid, added_by, added_at) VALUES(?,?,?) "
            "ON CONFLICT(uid) DO UPDATE SET added_by=excluded.added_by, added_at=excluded.added_at",
            (uid, ctx.author.id, _today()),
        )
        _db_exec("DELETE FROM whitelist WHERE uid=?", (uid,))
        blacklist[uid] = rec
        await ctx.reply(mention_author=False, view=_ok("Blacklisted", f"{member.mention} has been blacklisted."), ephemeral=True)

    # ── /unwhitelist ───────────────────────────────────────────────────────────
    @commands.hybrid_command(name="unwhitelist", description="Remove a user from whitelist")
    @app_commands.describe(member="User to remove from whitelist")
    async def slash_unwhitelist(self, ctx: commands.Context, member: discord.Member) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        uid = member.id
        if uid not in whitelist:
            await ctx.reply(mention_author=False, view=_err("Not Whitelisted", f"{member.mention} is not whitelisted."), ephemeral=True)
            return
        role_id = whitelist[uid].get("role_id")
        whitelist.pop(uid)
        _db_exec("DELETE FROM whitelist WHERE uid=?", (uid,))
        if role_id and ctx.guild:
            role = ctx.guild.get_role(role_id)
            if role:
                try:
                    await member.remove_roles(role, reason=f"Unwhitelisted by {ctx.author}")
                except Exception:
                    pass
        await ctx.reply(mention_author=False, view=_ok("Removed", f"{member.mention} removed from whitelist."), ephemeral=True)

    # ── /unblacklist ───────────────────────────────────────────────────────────
    @commands.hybrid_command(name="unblacklist", description="Remove a user from blacklist")
    @app_commands.describe(member="User to remove from blacklist")
    async def slash_unblacklist(self, ctx: commands.Context, member: discord.Member) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        uid = member.id
        if uid not in blacklist:
            await ctx.reply(mention_author=False, view=_err("Not Blacklisted", f"{member.mention} is not blacklisted."), ephemeral=True)
            return
        blacklist.pop(uid)
        _db_exec("DELETE FROM blacklist WHERE uid=?", (uid,))
        await ctx.reply(mention_author=False, view=_ok("Removed", f"{member.mention} removed from blacklist."), ephemeral=True)

    # ── /deleteuser ────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="deleteuser", description="Delete all stored data for a specific user (owner only)")
    @app_commands.describe(
        member="Discord user to erase data for",
        user_id="Numeric Discord user ID (useful if the user left the server)",
    )
    async def slash_deleteuser(
        self,
        ctx: commands.Context,
        member: discord.User | None = None,
        user_id: str | None = None,
    ) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return

        target_uid: int | None = None
        if member is not None:
            target_uid = member.id
        elif user_id is not None:
            raw = user_id.strip().lstrip("<@!").rstrip(">")
            if not raw.isdigit():
                await ctx.reply(
                    mention_author=False,
                    view=_err("Invalid User ID", "Provide a `@mention` or a numeric Discord user ID."),
                    ephemeral=True,
                )
                return
            target_uid = int(raw)

        if target_uid is None or target_uid <= 0:
            await ctx.reply(
                mention_author=False,
                view=_err("Missing User", "Specify a `member` or a numeric `user_id`.\n**Usage:** `.deleteuser <@user | user_id>`"),
                ephemeral=True,
            )
            return

        if target_uid == OWNER_ID:
            await ctx.reply(
                mention_author=False,
                view=_err("Not Allowed", "Cannot delete the bot owner record via `/deleteuser`."),
                ephemeral=True,
            )
            return

        wl_entry = whitelist.get(target_uid)
        role_id = wl_entry.get("role_id") if wl_entry else None
        if role_id and ctx.guild:
            role = ctx.guild.get_role(role_id)
            if role:
                try:
                    guild_member = ctx.guild.get_member(target_uid) or await ctx.guild.fetch_member(target_uid)
                    if guild_member:
                        await guild_member.remove_roles(role, reason=f"User data deleted by {ctx.author}")
                except Exception:
                    pass

        deleted = _delete_user_data(target_uid, clear_moderation_lists=True)
        total_removed = sum(deleted.values())

        await ctx.reply(
            mention_author=False,
            view=_ok(
                "User Data Deleted",
                f"Removed **{total_removed}** stored record(s) for <@{target_uid}> (`{target_uid}`).\n\n"
                f"• **User profile / usage:** {deleted['user_data']}\n"
                f"• **Saved presets:** {deleted['presets']}\n"
                f"• **API tokens:** {deleted['api_tokens']}\n"
                f"• **Web OAuth sessions:** {deleted['sessions']}\n"
                f"• **Key redemptions unlinked:** {deleted['keys_unlinked']}\n"
                f"• **Whitelist / Blacklist:** {deleted['whitelist']} / {deleted['blacklist']}",
            ),
            ephemeral=True,
        )

    # ── .reset ─────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="reset", description="Reset all saved data")
    async def cmd_reset(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return
        await self._do_reset(ctx)

    async def _do_reset(self, ctx: commands.Context) -> None:
        prompt = await ctx.reply(mention_author=False, view=_embed(
            f"{EMOJI_WARNING}  Confirm Reset",
            "This will **permanently delete** all data:\n"
            "• Whitelist & Blacklist\n• User data & Verification\n• Saved presets, API tokens & Web sessions\n• Keys\n• Stats (success/fail counts)\n\n"
            "Type `CONFIRM` within 30 seconds to proceed.",
        ))

        def check(m):
            return m.author.id == ctx.author.id and m.channel.id == ctx.channel.id and m.content == "CONFIRM"

        try:
            await self.bot.wait_for("message", check=check, timeout=30)
        except asyncio.TimeoutError:
            await prompt.edit(view=_err("Reset Cancelled", "No confirmation received — nothing was changed."))
            return

        # Clear all state in-place (avoid rebinding module-level names)
        whitelist.clear()
        blacklist.clear()
        user_data.clear()
        keys_db.clear()
        api_tokens.clear()
        verified.clear()
        _bot._expiry_notified.clear()
        _bot.files_obfuscated = 0
        _bot.files_failed = 0

        conn = _db_conn()
        try:
            conn.executescript("""
                DELETE FROM whitelist;
                DELETE FROM blacklist;
                DELETE FROM user_data;
                DELETE FROM presets;
                DELETE FROM api_tokens;
                DELETE FROM sessions;
                DELETE FROM keys;
                DELETE FROM stats;
            """)
            conn.commit()
        finally:
            conn.close()

        await ctx.reply(mention_author=False, view=_ok(
            "Reset Complete",
            "All whitelist, blacklist, user data, presets, tokens, sessions, keys, and stats have been cleared.",
        ))


async def setup(bot: commands.Bot) -> None:
    await bot.add_cog(AdminCog(bot))
