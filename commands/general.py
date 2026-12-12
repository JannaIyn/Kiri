"""General user-facing commands: help, cmds, ping, stats, usage, myinfo, info, redeem, verify."""

from __future__ import annotations

import time
import discord
from discord.ext import commands
from discord import app_commands

import bot as _bot
from bot import (
    # constants
    OWNER_ID, BOT_NAME, VERSION, BASE_DAILY_LIMIT, HOME_GUILD_ID,
    EMOJI_WARNING,
    # state dicts (mutable — mutations propagate fine)
    whitelist, blacklist, user_data, keys_db, verified,
    # UI helpers
    _ok, _err, _embed, _warn, _processing,
    # user / access helpers
    is_premium, on_cooldown, daily_count, effective_limit,
    _ensure_user, _save_user, is_verified, _today, _uptime,
    _require_message_channel_access,
    _website_url,
    _delete_user_data,
)


class _DeleteMyDataConfirmView(discord.ui.LayoutView):
    """Interactive confirmation view for /deletemydata."""

    def __init__(self, uid: int) -> None:
        super().__init__(timeout=60)
        self._uid = uid
        self.add_item(discord.ui.Container(
            discord.ui.TextDisplay(f"## {EMOJI_WARNING}  Delete Your Stored Data?"),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(
                "This will permanently delete your stored Kiri account records:\n"
                "• Daily usage counters, bonus credits & cooldowns\n"
                "• Active premium time & verification status (you will need to `/verify` again)\n"
                "• All saved presets, API tokens & active website sessions\n"
                "• Links from redeemed keys\n\n"
                "This action **cannot be undone**."
            ),
            discord.ui.Separator(visible=False),
            discord.ui.TextDisplay(f"-# {BOT_NAME}  •  {VERSION}"),
        ))
        confirm_btn = discord.ui.Button(label="Confirm Delete", style=discord.ButtonStyle.danger)
        cancel_btn = discord.ui.Button(label="Cancel", style=discord.ButtonStyle.secondary)
        confirm_btn.callback = self._on_confirm
        cancel_btn.callback = self._on_cancel
        self.add_item(discord.ui.ActionRow(confirm_btn, cancel_btn))

    async def _on_confirm(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != self._uid:
            await interaction.response.send_message(
                view=_err("Not Your Request", "Only the user who ran `/deletemydata` can confirm."),
                ephemeral=True,
            )
            return
        if self._uid in blacklist:
            await interaction.response.edit_message(
                view=_err("Access Denied", "Blacklisted accounts cannot erase moderation records directly. Contact support in Discord.")
            )
            return
        deleted = _delete_user_data(self._uid, clear_moderation_lists=False)
        total = sum(deleted.values())
        await interaction.response.edit_message(
            view=_ok(
                "Your Data Has Been Deleted",
                f"Removed **{total}** stored record(s) associated with your Discord user ID (`{self._uid}`).\n\n"
                f"• **Account & usage:** {deleted['user_data']}\n"
                f"• **Saved presets:** {deleted['presets']}\n"
                f"• **API tokens:** {deleted['api_tokens']}\n"
                f"• **Website sessions:** {deleted['sessions']}\n"
                f"• **Key links cleared:** {deleted['keys_unlinked']}",
            )
        )

    async def _on_cancel(self, interaction: discord.Interaction) -> None:
        if interaction.user.id != self._uid:
            await interaction.response.send_message(
                view=_err("Not Your Request", "Only the user who ran `/deletemydata` can cancel."),
                ephemeral=True,
            )
            return
        await interaction.response.edit_message(
            view=_embed("Deletion Cancelled", "No data was modified.")
        )


class GeneralCog(commands.Cog):
    def __init__(self, bot: commands.Bot) -> None:
        self.bot = bot

    # ── /help ──────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="help", description="How to use the bot")
    async def cmd_help(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        await ctx.reply(
            view=_embed(
                f"{BOT_NAME}  —  How to Use",
                fields=[
                    ("Step 1 — Submit your script", (
                        "**Option A — File upload**\n"
                        "Attach a `.lua` or `.txt` file and type `.obf`.\n\n"
                        "**Option B — Code block**\n"
                        "Paste your code in a code block and type `.obf`:\n"
                        "\\`\\`\\`lua\n"
                        "your code here\n"
                        "\\`\\`\\`\n\n"
                        "**Option C — Slash command**\n"
                        "Use `/obfuscate` — attach a file **or** paste code into the `code` field."
                    )),
                    ("Step 2 — Get your result", (
                        "The bot replies with a **Processing…** message while it works.\n"
                        "When done, the obfuscated file is sent to your **DMs** (or the same channel in DMs).\n"
                        "Links expire after **15 minutes** by default — use `expiration: off` to make them permanent."
                    )),
                    ("Protection Layers", (
                        "By default all 7 layers are applied: `rename`, `deadcode`, `flatten`, `fracture`, `junk`, `opaque`, `shuffle`.\n"
                        "Pass `layers:` with a comma-separated list to skip specific ones — e.g. `layers: rename,junk`.\n"
                        "Save your favourite combo with `/preset save` and load it instantly next time."
                    )),
                    ("Limits (Free)", (
                        f"**{BASE_DAILY_LIMIT} obfuscations/day** · **5-minute cooldown** · **100 KB** max file size · **Level 1** only.\n"
                        "Premium removes the daily limit, cooldown, and file size cap (2 MB), and unlocks Level 3 (Ultra).\n"
                        "Use `.usage` to see how many runs you have left today."
                    )),
                    ("Batch (Premium)", (
                        "Upload a `.zip` of `.lua`/`.txt` files via `/batch` — up to **20 files, 8 MB zip**.\n"
                        "Each script is obfuscated individually and the results are packed into a new zip for download."
                    )),
                    ("Tips", (
                        "• `.cmds` — full command list.\n"
                        "• `.myinfo` — your account tier & usage.\n"
                        "• `.redeem <key>` — activate a premium key.\n"
                        "• `/preset save` — save your settings as a named preset."
                    )),
                ],
            ),
            mention_author=False,
        )

    # ── /cmds ──────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="cmds", description="Show all available commands")
    async def cmd_cmds(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        uid = ctx.author.id

        obf_section = (
            "`.obf` — Attach a `.lua`/`.txt` file **or** paste a code block\n"
            "`/obfuscate` — Slash version (file, code, level, layers, preset, expiration)\n"
            "-# Result sent to DMs. Use `expiration: off` (slash) or `.obf false` (prefix) to store permanently.\n"
            "-# `layers:` — comma-separated list of layers to disable: `rename, deadcode, flatten, fracture, junk, opaque, shuffle`"
        )

        preset_section = (
            "`/preset save <name>` — Save current level, expiration & layer settings as a named preset\n"
            "`/preset list` — Show all your saved presets\n"
            "`/preset delete <name>` — Delete a preset\n"
            "-# Free users: up to **3** presets · Premium: up to **10**\n"
            "-# Load a preset in `/obfuscate` via the `preset:` field — overrides are still allowed"
        )

        info_section = (
            "`.ping` / `/ping` — Gateway latency\n"
            "`.stats` / `/stats` — Session statistics\n"
            "`.info` / `/info` — About the obfuscator\n"
            "`.usage` / `/usage` — Your daily usage & cooldown\n"
            "`.myinfo` / `/myinfo` — Your account tier & premium status\n"
            "`.redeem <key>` / `/redeem` — Activate a premium key\n"
            "`.deletemydata` / `/deletemydata` — Delete your stored account data\n"
            "`.help` / `/help` — How to use the bot\n"
            "/verify — Activate your account"
        )

        darklua_section = (
            "`.darklua [mode] [perm]` — Run darklua on your script **(premium only)**\n"
            "`/darklua` — Slash version (file, code, mode, permanent, preserve-name)\n"
            "-# Modes: `minify` (default) · `rename` · `clean` · `shrink` · `full`\n"
            "-# Add `perm` flag to store permanently · Add `preserve` to keep your original filename\n"
            "-# Click **Obfuscate** on the result card to protect the output in one step"
        )

        batch_section = (
            "`/batch <zip-file>` — Obfuscate all `.lua`/`.txt` scripts inside a `.zip` **(premium only)**\n"
            "-# Max **20 files**, **8 MB** zip · Results delivered as a new zip in your DMs"
        )

        incident_section = (
            "`/incident post <title> <description> [severity]` — Post a new status-page incident\n"
            "-# Severity: `info` (default) · `warning` · `critical`\n"
            "`/incident update <id> <status> [description]` — Update an incident's status\n"
            "-# Statuses: `investigating` · `identified` · `monitoring` · `resolved`\n"
            "`/incident resolve <id>` — Mark an incident as resolved\n"
            "`/incident list [limit]` — List recent incidents (up to 20)\n"
            "-# *Owner only*"
        )

        owner_section = (
            "`/genkey [days] [uses]` — Generate a premium key\n"
            "`/listkeys` — List all premium keys\n"
            "`/revokekey <key>` — Delete a key\n"
            "`/checkuser <user>` — Inspect a user's DB profile\n"
            "`/deleteuser [user] [user_id]` — Delete all stored data for a specific user\n"
            "`/whitelist <user>` · `/unwhitelist <user>` — Manage permanent-premium whitelist\n"
            "`/blacklist <user>` · `/unblacklist <user>` — Manage ban list\n"
            "`/listwhitelist` · `/listblacklist` — Show list members\n"
            "`/gift <user> <credits>` — Give extra daily uses **(owner & premium)**\n"
            "`.maintenance on/off` — Toggle maintenance mode\n"
            "`.reset` — Wipe all data (with confirmation)"
        )

        fields = [
            ("Obfuscate", obf_section),
            ("Presets", preset_section),
            ("Info", info_section),
            ("Darklua (Premium)", darklua_section),
            ("Batch (Premium)", batch_section),
            ("Incidents (Owner)", incident_section),
        ]
        if uid == OWNER_ID:
            fields.append(("Owner", owner_section))

        await ctx.reply(
            view=_embed(f"{BOT_NAME}  —  Commands", fields=fields),
            mention_author=False,
        )

    # ── /ping ──────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="ping", description="Check gateway latency")
    async def cmd_ping(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        await ctx.reply(
            view=_embed("Pong", f"Gateway latency: **{round(self.bot.latency * 1000)} ms**"),
            mention_author=False,
        )

    # ── /stats ─────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="stats", description="Session statistics")
    async def cmd_stats(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        await ctx.reply(
            view=_embed("Statistics", (
                f"**Uptime** — {_uptime()}\n"
                f"**Succeeded** — {_bot.files_obfuscated}\n"
                f"**Failed** — {_bot.files_failed}"
            )),
            mention_author=False,
        )

    # ── /usage ─────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="usage", description="Show your obfuscation usage")
    async def cmd_usage(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        from datetime import datetime, timezone, timedelta
        uid = ctx.author.id
        await _ensure_user(uid)
        today = daily_count(uid)
        limit = effective_limit(uid)
        remaining = max(0, limit - today) if uid != OWNER_ID else 10**9
        cooldown = on_cooldown(uid)
        reset_at = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
        if cooldown > 0:
            mins, secs = divmod(int(cooldown), 60)
            cooldown_text = f"{mins}m {secs}s" if mins else f"{secs}s"
        else:
            cooldown_text = "Ready"
        await ctx.reply(
            view=_embed("Usage", (
                f"**Today** — {today}\n"
                f"**Remaining** — {'Unlimited' if uid == OWNER_ID else remaining}\n"
                f"**Cooldown** — {cooldown_text}\n"
                f"**Resets** — <t:{int(reset_at.timestamp()) + 86400}:R>"
            )),
            mention_author=False,
        )

    # ── /myinfo ────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="myinfo", description="Show your account status")
    async def cmd_myinfo(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        uid = ctx.author.id
        await _ensure_user(uid)
        ud = user_data.get(uid, {})
        premium_until = float(ud.get("premium_until", 0.0))
        whitelist_state = "Yes" if uid in whitelist or uid == OWNER_ID else "No"
        blacklist_state = "Yes" if uid in blacklist else "No"
        usage_value = "∞" if uid == OWNER_ID or is_premium(uid) else f"{daily_count(uid)}/{effective_limit(uid)}"
        expires_str = (
            "Never" if uid == OWNER_ID
            else ("No expiry" if uid in whitelist
            else (f"<t:{int(premium_until)}:R>" if premium_until > time.time()
            else "N/A"))
        )
        cd_str = f"{int(on_cooldown(uid))}s" if on_cooldown(uid) > 0 else "Ready"
        await ctx.reply(
            view=_embed(f"{ctx.author.display_name}'s Info", (
                f"**Premium** — {'Yes' if is_premium(uid) else 'No'}\n"
                f"**Expires** — {expires_str}\n"
                f"**Whitelist** — {whitelist_state}\n"
                f"**Blacklist** — {blacklist_state}\n"
                f"**Daily Usage** — {usage_value}\n"
                f"**Cooldown** — {cd_str}"
            )),
            mention_author=False,
        )

    # ── /info ──────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="info", description="About the obfuscator")
    async def cmd_info(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        await ctx.reply(
            view=_embed(
                f"{BOT_NAME}  {VERSION}",
                fields=[
                    ("What it does", (
                        "Your script is compiled into a custom bytecode format, wrapped in an encrypted payload, "
                        "and shipped with an embedded interpreter. The original source is never present at runtime. "
                        "Every build is unique — no two outputs share any pattern, key, or structure."
                    )),
                    ("Protection", (
                        "Every output is unique — randomised keys, opcode layout, blob structure, "
                        "and junk injection. No two builds share any pattern."
                    )),
                    ("Environment Integrity", (
                        "Each protected script verifies its runtime environment before executing. "
                        "Any attempt to hook, inspect, or modify it causes it to produce incorrect output silently."
                    )),
                    ("Compatibility", (
                        "**Input:** Lua 5.1 · Luau (Roblox)\n"
                        "**Output runs on:**\n"
                        "Roblox executors — Synapse X, KRNL, Fluxus, Delta, Wave\n"
                        "FiveM · Lua 5.1 · LuaJIT"
                    )),
                ],
            ),
            mention_author=False,
        )

    # ── /redeem ────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="redeem", description="Redeem a premium key")
    @app_commands.describe(key="Your premium key (format: XXXX-XXXX-XXXX-XXXX)")
    async def cmd_redeem(self, ctx: commands.Context, key: str) -> None:
        if not await _require_message_channel_access(ctx):
            return
        key = key.upper().strip()
        rec = keys_db.get(key)

        if not rec:
            await ctx.reply(mention_author=False, view=_err("Invalid Key", "That key does not exist."), ephemeral=True)
            return
        if rec.get("expires") and time.time() > rec["expires"]:
            await ctx.reply(mention_author=False, view=_err("Key Expired", "That key has expired."), ephemeral=True)
            return

        max_uses  = rec.get("max_uses", 1)
        use_count = rec.get("use_count", 0)
        uid       = ctx.author.id

        if max_uses == 1 and rec.get("redeemed_by") and rec["redeemed_by"] == uid:
            await ctx.reply(mention_author=False, view=_err("Already Redeemed", "You have already redeemed this key."), ephemeral=True)
            return
        if max_uses == 1 and rec.get("redeemed_by"):
            await ctx.reply(mention_author=False, view=_err("Already Redeemed", "That key has already been used."), ephemeral=True)
            return
        if max_uses > 1 and use_count >= max_uses:
            await ctx.reply(mention_author=False, view=_err("Key Exhausted", f"This key has reached its maximum uses ({max_uses})."), ephemeral=True)
            return

        premium_until = time.time() + rec.get("duration_days", 30) * 86400

        await _ensure_user(uid)
        user_data[uid]["premium_until"]  = premium_until
        user_data[uid]["cooldown_until"] = 0.0
        await _save_user(uid)

        rec["use_count"] = use_count + 1
        if max_uses == 1:
            rec["redeemed_by"] = uid
        from bot import _db_exec
        _db_exec(
            "UPDATE keys SET use_count=?, redeemed_by=? WHERE key=?",
            (rec["use_count"], rec.get("redeemed_by"), key),
        )

        await ctx.reply(
            mention_author=False,
            view=_ok("Key Redeemed", f"Premium activated! Expires <t:{int(premium_until)}:R>."),
            ephemeral=True,
        )

    # ── /verify ────────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="verify", description="Activate your account")
    async def cmd_verify(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        uid = ctx.author.id

        if uid in blacklist:
            await ctx.reply(
                view=_err("Access Denied", "You are not permitted to use this bot."),
                ephemeral=True,
                mention_author=False,
            )
            return

        # ── Guild membership check ─────────────────────────────────────────────
        if uid != OWNER_ID and HOME_GUILD_ID:
            home_guild = self.bot.get_guild(HOME_GUILD_ID)
            if home_guild:
                try:
                    await home_guild.fetch_member(uid)
                except discord.NotFound:
                    await ctx.reply(
                        view=_err(
                            "Server Membership Required",
                            "You must join our Discord server before verifying.\n\n"
                            "**Join here:** https://discord.gg/6Jbr4QgFRZ\n\n"
                            "Once you've joined, run `/verify` again.",
                        ),
                        ephemeral=True,
                        mention_author=False,
                    )
                    return
                except discord.HTTPException:
                    pass  # Can't check — allow through

        if uid in verified:
            site = _website_url()
            msg = "Your account is already verified. You can use all obfuscation commands."
            if site:
                msg += f"\n\nLog in to the website: {site}/auth/login"
            await ctx.reply(view=_embed("Already Verified ✓", msg), ephemeral=True, mention_author=False)
            return

        await _ensure_user(uid)
        verified.add(uid)
        user_data[uid]["verified"] = 1
        await _save_user(uid)
        site = _website_url()
        body = (
            f"Welcome, **{ctx.author.display_name}**! Your account is now active.\n\n"
            "You can now use `.obf` (or `/obfuscate`) to protect your Lua scripts.\n"
            f"**Free plan:** {BASE_DAILY_LIMIT} obfuscations per day · Level 1 protection · 100 KB limit."
        )
        if site:
            body += f"\n\n**Website login:** {site}/auth/login\nSign in with Discord — your premium status carries over automatically."
        await ctx.reply(view=_embed("Verified ✓", body), ephemeral=True, mention_author=False)

    # ── /deletemydata ──────────────────────────────────────────────────────────
    @commands.hybrid_command(name="deletemydata", description="Permanently delete all your stored Kiri account data")
    async def cmd_deletemydata(self, ctx: commands.Context) -> None:
        if not await _require_message_channel_access(ctx):
            return
        uid = ctx.author.id
        if uid == OWNER_ID:
            await ctx.reply(
                view=_err("Not Available", "The bot owner account cannot be deleted via `/deletemydata`."),
                ephemeral=True,
                mention_author=False,
            )
            return
        if uid in blacklist:
            await ctx.reply(
                view=_err("Access Denied", "Blacklisted accounts cannot erase moderation records directly. Contact support in Discord."),
                ephemeral=True,
                mention_author=False,
            )
            return
        await ctx.reply(view=_DeleteMyDataConfirmView(uid), ephemeral=True, mention_author=False)


async def setup(bot: commands.Bot) -> None:
    await bot.add_cog(GeneralCog(bot))
