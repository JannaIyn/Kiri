"""Obfuscation commands: .obf, .darklua, /obfuscate, /darklua, /batch, .testobf."""

from __future__ import annotations

import asyncio
import io
import os
import random
import secrets
import string
import time
import zipfile
from datetime import datetime, timezone, timedelta

import discord
from discord.ext import commands
from discord import app_commands

import bot as _bot
from bot import (
    # constants
    OWNER_ID, BOT_NAME,
    LEVEL_MAP, LEVEL_NAMES, ALLOWED_EXT,
    UPLOADS_DIR, OBFUSCATED_DIR,
    DARKLUA_STORAGE_TEMP_CH, DARKLUA_STORAGE_PERM_CH,
    STORAGE_TEMP_CH, STORAGE_PERM_CH,
    TEMP_STORAGE_TTL, LUA_BIN,
    MAX_INPUT_BYTES, FREE_MAX_BYTES,
    BASE_DAILY_LIMIT, COOLDOWN_SECS,
    _VALID_LAYERS, _parse_layers,
    # state
    blacklist, user_data,
    # UI helpers
    _ok, _err, _warn, _processing,
    _DarkluaResultView,
    # user helpers
    is_premium, on_cooldown, daily_count, effective_limit,
    _ensure_user, _fmt_bytes,
    _require_message_channel_access, _require_interaction_channel_access,
    _download, _extract_code_block, _strip_code_fences,
    _preserve_out_name,
    # obfuscation
    do_obfuscate, obfuscate_file, run_darklua,
)
from commands.presets import _preset_autocomplete


_BATCH_MAX_FILES  = 20
_BATCH_MAX_ZIP_MB = 8
_BATCH_MAX_ZIP_B  = _BATCH_MAX_ZIP_MB * 1024 * 1024


class ObfuscateCog(commands.Cog):
    def __init__(self, bot: commands.Bot) -> None:
        self.bot = bot

    # ── .obf ──────────────────────────────────────────────────────────────────
    @commands.command(name="obf")
    async def cmd_obf(self, ctx: commands.Context) -> None:
        attachment = ctx.message.attachments[0] if ctx.message.attachments else None
        raw_code: bytes | None = None

        if attachment is None:
            raw_code = _extract_code_block(ctx.message.content)
            if raw_code is None:
                await ctx.reply(
                    view=_err(
                        "No Input",
                        "Attach a `.lua` or `.txt` file, or paste your code in a code block.\n\n"
                        "**Example:**\n`.obf`\n\\`\\`\\`lua\nyour code here\n\\`\\`\\`",
                    ),
                    mention_author=False,
                )
                return

        if not await _require_message_channel_access(ctx):
            return

        _raw_tokens  = ctx.message.content.split()
        _flag_tokens = [t.lower() for t in _raw_tokens[1:] if not t.startswith("`")]
        _EXP_VALS     = {"false", "0", "no", "off", "true", "1", "yes", "on"}
        _LEVEL_TOK    = {"basic", "b", "1", "ultra", "u", "3"}
        _PRESERVE_TOK = {"preserve", "keepname", "name", "pn"}
        level_arg      = "basic"
        expiration_arg = "true"
        preserve_name  = False
        for tok in _flag_tokens:
            if tok in _LEVEL_TOK:
                level_arg = tok
            elif tok in _EXP_VALS:
                expiration_arg = tok
            elif tok in _PRESERVE_TOK:
                preserve_name = True

        level_num  = LEVEL_MAP.get(level_arg, 1)
        expiration = expiration_arg not in ("false", "0", "no", "off")

        uid = ctx.author.id
        if preserve_name and uid != OWNER_ID and not is_premium(uid):
            await ctx.reply(
                view=_err("Premium Required", "The **preserve file name** option is a premium feature."),
                mention_author=False,
            )
            return
        if level_num == 3 and uid != OWNER_ID and not is_premium(uid):
            await ctx.reply(
                view=_err(
                    "Premium Required",
                    "**Ultra** obfuscation is a **premium** feature.\n"
                    "Use `.redeem <key>` to activate a premium key.",
                ),
                mention_author=False,
            )
            return

        is_dm  = ctx.channel.type is discord.ChannelType.private
        _no_ping = discord.AllowedMentions(replied_user=False, everyone=False, roles=False, users=False)

        async def _usage_notify_send(content: str):
            try:
                await ctx.send(content=content, allowed_mentions=_no_ping)
            except Exception:
                pass

        if is_dm:
            processing_msg = await ctx.reply(view=_processing(), mention_author=False, allowed_mentions=_no_ping)

            async def _dm_edit(**kwargs):
                try:
                    return await processing_msg.edit(allowed_mentions=_no_ping, **kwargs)
                except Exception:
                    return await ctx.send(allowed_mentions=_no_ping, **kwargs)

            try:
                await do_obfuscate(
                    ctx.author, attachment, level_num, expiration,
                    _dm_edit, _dm_edit,
                    notify_send=None,
                    usage_notify=_usage_notify_send,
                    raw_code=raw_code,
                    preserve_name=preserve_name,
                )
            except Exception as ex:
                print(f"[OBF] unhandled error (dm): {ex!r}")
                try:
                    await processing_msg.edit(
                        view=_err("Internal Error", f"An unexpected error occurred.\n`{ex!r}`"),
                        allowed_mentions=_no_ping,
                    )
                except Exception:
                    pass
        else:
            if uid != OWNER_ID and not is_premium(uid):
                rem = on_cooldown(uid)
                if rem > 0:
                    cd_ts = int(user_data.get(uid, {}).get("cooldown_until", time.time() + rem))
                    await ctx.reply(view=_warn("Cooldown Active", f"You can obfuscate again <t:{cd_ts}:R>."), mention_author=False, allowed_mentions=_no_ping)
                    return
                if daily_count(uid) >= effective_limit(uid):
                    midnight_ts = int((datetime.now(timezone.utc).replace(
                        hour=0, minute=0, second=0, microsecond=0
                    ) + timedelta(days=1)).timestamp())
                    await ctx.reply(
                        view=_warn("Daily Limit Reached",
                            f"You have used all **{effective_limit(uid)}** obfuscations for today.\nResets <t:{midnight_ts}:R> at <t:{midnight_ts}:t>."),
                        mention_author=False,
                        allowed_mentions=_no_ping,
                    )
                    return

            processing_msg = await ctx.reply(view=_processing(), mention_author=False, allowed_mentions=_no_ping)

            async def _edit(**kwargs):
                try:
                    return await processing_msg.edit(allowed_mentions=_no_ping, **kwargs)
                except Exception:
                    return await ctx.send(allowed_mentions=_no_ping, **kwargs)

            async def _dm_send(**kwargs):
                try:
                    return await ctx.author.send(allowed_mentions=_no_ping, **kwargs)
                except Exception as ex:
                    print(f"[OBF] dm_send error: {ex!r}")

            try:
                await do_obfuscate(
                    ctx.author, attachment, level_num, expiration,
                    _edit, _dm_send,
                    notify_send=_edit,
                    usage_notify=_usage_notify_send,
                    raw_code=raw_code,
                    preserve_name=preserve_name,
                )
            except Exception as ex:
                print(f"[OBF] unhandled error: {ex!r}")
                try:
                    await processing_msg.edit(
                        view=_err("Internal Error", f"An unexpected error occurred.\n`{ex!r}`"),
                        allowed_mentions=_no_ping,
                    )
                except Exception:
                    pass

    # ── .darklua ───────────────────────────────────────────────────────────────
    @commands.command(name="darklua")
    async def cmd_darklua(self, ctx: commands.Context) -> None:
        uid = ctx.author.id
        if uid != OWNER_ID and not is_premium(uid):
            await ctx.reply(mention_author=False, view=_err("Premium Required",
                "Darklua pre-processing is a **premium** feature.\n"
                "Use `.redeem <key>` to activate a premium key."))
            return
        if not await _require_message_channel_access(ctx):
            return
        if _bot._maintenance_mode and uid != OWNER_ID:
            await ctx.reply(mention_author=False, view=_warn("Maintenance Mode",
                "The obfuscator is temporarily offline for maintenance.\nPlease try again later."))
            return

        raw_parts = ctx.message.content.split()[1:]
        mode          = "minify"
        permanent     = False
        preserve_name = False
        for a in raw_parts:
            al = a.lower()
            if al in ("full", "f"):
                mode = "full"
            elif al in ("rename", "r"):
                mode = "rename"
            elif al in ("clean", "c"):
                mode = "clean"
            elif al in ("shrink", "s"):
                mode = "shrink"
            elif al in ("perm", "permanent", "p"):
                permanent = True
            elif al in ("false", "0", "no", "off"):
                permanent = False
            elif al in ("preserve", "keepname", "name", "pn"):
                preserve_name = True

        attachment = ctx.message.attachments[0] if ctx.message.attachments else None
        raw_code: bytes | None = None
        if attachment is None:
            raw_code = _extract_code_block(ctx.message.content)
            if raw_code is None:
                await ctx.reply(mention_author=False, view=_err("No Input",
                    "Attach a `.lua` or `.txt` file, or paste your code in a code block.\n\n"
                    "**Modes:**\n"
                    "`.darklua` — minify only\n"
                    "`.darklua rename` — rename variables only\n"
                    "`.darklua clean` — Luau compat (strip types, compound ops, interpolation)\n"
                    "`.darklua shrink` — all clean rules + dead-code removal & optimisation\n"
                    "`.darklua full` — minify + rename variables\n"
                    "`.darklua <mode> perm` — store result permanently"))
                return

        fname = "code_block.lua" if raw_code is not None else (attachment.filename or "upload")
        if raw_code is None and not fname.lower().endswith(ALLOWED_EXT):
            await ctx.reply(mention_author=False, view=_err("Unsupported File",
                f"`{fname}` — only `.lua` or `.txt` are supported."))
            return

        _MODE_LABELS = {
            "full":   "full (minify + rename)",
            "rename": "rename only",
            "clean":  "clean (Luau compat)",
            "shrink": "shrink (dead-code + optimise)",
        }
        mode_label = _MODE_LABELS.get(mode, "minify")
        _no_ping   = discord.AllowedMentions(replied_user=False, everyone=False, roles=False, users=False)
        processing_msg = await ctx.reply(mention_author=False,
            view=_processing(f"Running darklua [{mode_label}]…"), allowed_mentions=_no_ping)

        if raw_code is not None:
            content = raw_code
        else:
            try:
                content = await asyncio.to_thread(_download, attachment.url)
            except Exception as e:
                await processing_msg.edit(view=_err("Download Failed", f"`{e!r}`"))
                return

        os.makedirs(UPLOADS_DIR,    exist_ok=True)
        os.makedirs(OBFUSCATED_DIR, exist_ok=True)
        in_path    = os.path.join(UPLOADS_DIR, f"dlua_{secrets.token_hex(12)}.lua")
        _dlua_can_preserve = (uid == OWNER_ID or is_premium(uid))
        dlua_fname = _preserve_out_name(fname, "darklua-") if (preserve_name and _dlua_can_preserve) else "darklua-" + "".join(random.choices(string.ascii_letters + string.digits, k=16)) + ".lua"
        dlua_path  = os.path.join(OBFUSCATED_DIR, dlua_fname)

        try:
            with open(in_path, "wb") as fh:
                fh.write(content)
        except OSError as e:
            await processing_msg.edit(view=_err("Internal Error", f"Could not save upload: `{e!r}`"))
            return

        t0 = time.monotonic()
        ok, info = await asyncio.to_thread(run_darklua, in_path, dlua_path, mode)
        elapsed = time.monotonic() - t0

        try:
            if os.path.exists(in_path): os.remove(in_path)
        except OSError:
            pass

        if not ok:
            try:
                if os.path.exists(dlua_path): os.remove(dlua_path)
            except OSError:
                pass
            await processing_msg.edit(view=_err("Darklua Failed", f"```\n{info[:1500]}\n```"))
            return

        in_sz   = len(content)
        dlua_sz = os.path.getsize(dlua_path)
        dl_url  = "#"
        storage_ch_id  = 0
        storage_msg_id = 0
        exp_ts  = int(time.time() + TEMP_STORAGE_TTL)

        try:
            if permanent:
                store_ch      = self.bot.get_channel(DARKLUA_STORAGE_PERM_CH)
                storage_ch_id = DARKLUA_STORAGE_PERM_CH
            else:
                store_ch      = self.bot.get_channel(DARKLUA_STORAGE_TEMP_CH)
                storage_ch_id = DARKLUA_STORAGE_TEMP_CH
            if store_ch:
                sm = await store_ch.send(file=discord.File(dlua_path, filename=dlua_fname))
                dl_url         = sm.attachments[0].url
                storage_msg_id = sm.id
                if not permanent:
                    async def _expire(m=sm):
                        await asyncio.sleep(TEMP_STORAGE_TTL)
                        try: await m.delete()
                        except Exception: pass
                    asyncio.create_task(_expire())
        except Exception as ex:
            print(f"[DLUA] upload error: {ex!r}")
        finally:
            try:
                if os.path.exists(dlua_path): os.remove(dlua_path)
            except OSError:
                pass

        result_view = _DarkluaResultView(
            dl_url=dl_url, fname=fname, in_sz=in_sz, out_sz=dlua_sz,
            elapsed=elapsed, ch_id=storage_ch_id, msg_id=storage_msg_id,
            uid=uid, exp_ts=exp_ts, permanent=permanent, mode=mode,
        )
        if ctx.guild is None:
            await processing_msg.edit(view=result_view, allowed_mentions=_no_ping)
        else:
            try:
                await ctx.author.send(view=result_view)
            except Exception:
                await processing_msg.edit(view=result_view, allowed_mentions=_no_ping)
                return
            await processing_msg.edit(
                view=_ok("Check your DMs", "I sent the darklua result to your DMs."),
                allowed_mentions=_no_ping,
            )

    # ── /obfuscate ─────────────────────────────────────────────────────────────
    @app_commands.command(name="obfuscate", description="Obfuscate a Lua script")
    @app_commands.describe(
        file="Upload a .lua or .txt file (optional if using the code field)",
        code="Paste your Lua code directly (optional if uploading a file)",
        expiration="Enable temporary expiration (default: on)",
        level="Obfuscation level — Ultra requires premium",
        preserve_name="Keep original filename as obfuscated-<name>.lua (premium only)",
        preset="Load settings from a saved preset (overrides level, expiration, preserve-name, layers)",
        layers="Disable specific layers (comma-separated): rename, deadcode, flatten, fracture, junk, opaque, shuffle",
    )
    @app_commands.choices(level=[
        app_commands.Choice(name="Basic (free)", value="basic"),
        app_commands.Choice(name="Ultra (premium only)", value="ultra"),
    ])
    @app_commands.autocomplete(preset=_preset_autocomplete)
    async def slash_obfuscate(
        self,
        interaction: discord.Interaction,
        file: discord.Attachment | None = None,
        code: str | None = None,
        expiration: bool = True,
        level: str = "basic",
        preserve_name: bool = False,
        preset: str | None = None,
        layers: str | None = None,
    ) -> None:
        from bot import _preset_get
        uid = interaction.user.id

        # ── Apply preset ───────────────────────────────────────────────────────
        if preset is not None:
            _p = _preset_get(uid, preset)
            if _p is None:
                await interaction.response.send_message(
                    view=_err("Preset Not Found", f"No preset named **`{preset}`**.\nUse `/preset list` to see your saved presets."),
                    ephemeral=True,
                )
                return
            level         = _p["level"]
            expiration    = bool(_p["expiration"])
            preserve_name = bool(_p["preserve_name"])
            if layers is None:
                layers = _p.get("layers") or None

        # ── Validate layers ────────────────────────────────────────────────────
        disabled_layers, bad_layers = _parse_layers(layers)
        if bad_layers:
            valid_list = ", ".join(sorted(_VALID_LAYERS))
            await interaction.response.send_message(
                view=_err("Invalid Layer(s)",
                    f"Unknown layer(s): {', '.join(f'`{b}`' for b in bad_layers)}\n\n"
                    f"Valid names: `{valid_list}`"),
                ephemeral=True)
            return

        if preserve_name and uid != OWNER_ID and not is_premium(uid):
            await interaction.response.send_message(
                view=_err("Premium Required", "The **preserve file name** option is a premium feature."),
                ephemeral=True,
            )
            return
        if LEVEL_MAP.get(level.lower(), 1) == 3 and uid != OWNER_ID and not is_premium(uid):
            await interaction.response.send_message(
                view=_err(
                    "Premium Required",
                    "**Ultra** obfuscation is a **premium** feature.\n"
                    "Use `.redeem <key>` to activate a premium key.",
                ),
                ephemeral=True,
            )
            return

        raw_code: bytes | None = None
        if file is None:
            if code is None:
                await interaction.response.send_message(
                    view=_err("No Input", "Provide a `.lua`/`.txt` file **or** paste your code in the `code` field."),
                    ephemeral=True,
                )
                return
            raw_code = _strip_code_fences(code)

        if not await _require_interaction_channel_access(interaction, interaction.response.send_message):
            return

        is_dm = interaction.channel and interaction.channel.type is discord.ChannelType.private

        await interaction.response.send_message(view=_processing(), ephemeral=False)

        async def _edit_response(**kwargs):
            try:
                return await interaction.edit_original_response(**kwargs)
            except Exception as ex:
                print(f"[SLASH_OBF] edit error: {ex!r}")

        async def _dm_send(**kwargs):
            try:
                return await interaction.user.send(**kwargs)
            except Exception as ex:
                print(f"[SLASH_OBF] dm_send error: {ex!r}")

        level_num = LEVEL_MAP.get(level.lower(), 1)

        if is_dm:
            try:
                await do_obfuscate(
                    interaction.user, file, level_num, expiration,
                    _edit_response, _edit_response,
                    notify_send=None,
                    usage_notify=None,
                    raw_code=raw_code,
                    preserve_name=preserve_name,
                    disabled_layers=disabled_layers,
                )
            except Exception as ex:
                print(f"[SLASH_OBF] unhandled error (dm): {ex!r}")
                try:
                    await _edit_response(view=_err("Internal Error", f"An unexpected error occurred.\n`{ex!r}`"))
                except Exception:
                    pass
        else:
            try:
                await do_obfuscate(
                    interaction.user, file, level_num, expiration,
                    _edit_response, _dm_send,
                    notify_send=_edit_response,
                    usage_notify=None,
                    raw_code=raw_code,
                    preserve_name=preserve_name,
                    disabled_layers=disabled_layers,
                )
            except Exception as ex:
                print(f"[SLASH_OBF] unhandled error: {ex!r}")
                try:
                    await _edit_response(view=_err("Internal Error", f"An unexpected error occurred.\n`{ex!r}`"))
                except Exception:
                    pass

    # ── /darklua ───────────────────────────────────────────────────────────────
    @app_commands.command(name="darklua", description="Process with darklua, then optionally obfuscate (premium only)")
    @app_commands.describe(
        file="Upload a .lua or .txt file",
        code="Paste your Lua code directly (optional if uploading a file)",
        mode="Processing mode — minify, rename, clean, shrink, or full (minify + rename)",
        permanent="Store the output permanently with no expiry (default: temporary, 15 min)",
        preserve_name="Keep original filename as darklua-<name>.lua (premium only)",
    )
    @app_commands.choices(mode=[
        app_commands.Choice(name="Minify — compress whitespace and remove comments",          value="minify"),
        app_commands.Choice(name="Rename — rename variables only",                            value="rename"),
        app_commands.Choice(name="Clean — strip types, compound ops, string interpolation",   value="clean"),
        app_commands.Choice(name="Shrink — clean + dead-code removal & constant folding",     value="shrink"),
        app_commands.Choice(name="Full — minify + rename variables",                          value="full"),
    ])
    async def slash_darklua(
        self,
        interaction: discord.Interaction,
        file:          discord.Attachment | None = None,
        code:          str | None  = None,
        mode:          str         = "minify",
        permanent:     bool        = False,
        preserve_name: bool        = False,
    ) -> None:
        uid = interaction.user.id
        if uid != OWNER_ID and uid in blacklist:
            await interaction.response.send_message(
                view=_err("Access Denied", "You are not permitted to use this bot."),
                ephemeral=True,
            )
            return
        if uid != OWNER_ID and not is_premium(uid):
            await interaction.response.send_message(
                view=_err("Premium Required",
                    "Darklua pre-processing is a **premium** feature.\n"
                    "Use `.redeem <key>` to activate a premium key."),
                ephemeral=True,
            )
            return

        raw_code: bytes | None = None
        if file is None:
            if code is None:
                await interaction.response.send_message(
                    view=_err("No Input", "Provide a `.lua`/`.txt` file **or** paste code in the `code` field."),
                    ephemeral=True,
                )
                return
            raw_code = _strip_code_fences(code)

        if not await _require_interaction_channel_access(interaction, interaction.response.send_message):
            return
        if _bot._maintenance_mode and uid != OWNER_ID:
            await interaction.response.send_message(
                view=_warn("Maintenance Mode", "The obfuscator is temporarily offline.\nPlease try again later."),
                ephemeral=True,
            )
            return

        _MODE_LABELS_SL = {
            "full":   "full (minify + rename)",
            "rename": "rename only",
            "clean":  "clean (Luau compat)",
            "shrink": "shrink (dead-code + optimise)",
        }
        mode_label = _MODE_LABELS_SL.get(mode, "minify")
        fname      = "code_block.lua" if raw_code is not None else (file.filename or "upload")
        await interaction.response.send_message(view=_processing(f"Running darklua [{mode_label}]…"))

        async def _edit(**kwargs):
            try:
                return await interaction.edit_original_response(**kwargs)
            except Exception as ex:
                print(f"[SLASH_DLUA] edit error: {ex!r}")

        if raw_code is not None:
            content = raw_code
        else:
            try:
                content = await asyncio.to_thread(_download, file.url)
            except Exception as e:
                await _edit(view=_err("Download Failed", f"`{e!r}`"))
                return

        os.makedirs(UPLOADS_DIR,    exist_ok=True)
        os.makedirs(OBFUSCATED_DIR, exist_ok=True)
        in_path    = os.path.join(UPLOADS_DIR, f"dlua_{secrets.token_hex(12)}.lua")
        _dlua_can_preserve_sl = (uid == OWNER_ID or is_premium(uid))
        dlua_fname = _preserve_out_name(fname, "darklua-") if (preserve_name and _dlua_can_preserve_sl) else "darklua-" + "".join(random.choices(string.ascii_letters + string.digits, k=16)) + ".lua"
        dlua_path  = os.path.join(OBFUSCATED_DIR, dlua_fname)

        try:
            with open(in_path, "wb") as fh:
                fh.write(content)
        except OSError as e:
            await _edit(view=_err("Internal Error", f"Could not save upload: `{e!r}`"))
            return

        t0 = time.monotonic()
        ok, info = await asyncio.to_thread(run_darklua, in_path, dlua_path, mode)
        elapsed = time.monotonic() - t0

        try:
            if os.path.exists(in_path): os.remove(in_path)
        except OSError:
            pass

        if not ok:
            try:
                if os.path.exists(dlua_path): os.remove(dlua_path)
            except OSError:
                pass
            await _edit(view=_err("Darklua Failed", f"```\n{info[:1500]}\n```"))
            return

        in_sz   = len(content)
        dlua_sz = os.path.getsize(dlua_path)
        dl_url  = "#"
        storage_ch_id  = 0
        storage_msg_id = 0
        exp_ts  = int(time.time() + TEMP_STORAGE_TTL)

        try:
            if permanent:
                store_ch      = self.bot.get_channel(DARKLUA_STORAGE_PERM_CH)
                storage_ch_id = DARKLUA_STORAGE_PERM_CH
            else:
                store_ch      = self.bot.get_channel(DARKLUA_STORAGE_TEMP_CH)
                storage_ch_id = DARKLUA_STORAGE_TEMP_CH
            if store_ch:
                sm = await store_ch.send(file=discord.File(dlua_path, filename=dlua_fname))
                dl_url         = sm.attachments[0].url
                storage_msg_id = sm.id
                if not permanent:
                    async def _expire(m=sm):
                        await asyncio.sleep(TEMP_STORAGE_TTL)
                        try: await m.delete()
                        except Exception: pass
                    asyncio.create_task(_expire())
        except Exception as ex:
            print(f"[SLASH_DLUA] upload error: {ex!r}")
        finally:
            try:
                if os.path.exists(dlua_path): os.remove(dlua_path)
            except OSError:
                pass

        result_view = _DarkluaResultView(
            dl_url=dl_url, fname=fname, in_sz=in_sz, out_sz=dlua_sz,
            elapsed=elapsed, ch_id=storage_ch_id, msg_id=storage_msg_id,
            uid=uid, exp_ts=exp_ts, permanent=permanent, mode=mode,
        )
        in_guild = interaction.guild is not None
        if in_guild:
            try:
                await interaction.user.send(view=result_view)
                await _edit(view=_ok("Check your DMs", "I sent the darklua result to your DMs."))
            except Exception:
                await _edit(view=result_view)
        else:
            await _edit(view=result_view)

    # ── /batch ─────────────────────────────────────────────────────────────────
    @app_commands.command(name="batch", description="Obfuscate multiple .lua scripts from a .zip file (premium only)")
    @app_commands.describe(
        file="A .zip file containing .lua or .txt scripts (max 20 files, 8 MB)",
        level="Obfuscation level",
        layers="Disable specific layers (comma-separated): rename, deadcode, flatten, fracture, junk, opaque, shuffle",
    )
    @app_commands.choices(level=[
        app_commands.Choice(name="Basic",                value="basic"),
        app_commands.Choice(name="Ultra (premium only)", value="ultra"),
    ])
    async def slash_batch(
        self,
        interaction: discord.Interaction,
        file:   discord.Attachment,
        level:  str = "basic",
        layers: str | None = None,
    ) -> None:
        uid = interaction.user.id

        if uid != OWNER_ID and not is_premium(uid):
            await interaction.response.send_message(
                view=_err("Premium Required",
                    "**Batch obfuscation** is a premium feature.\n"
                    "Use `/redeem <key>` to activate a premium key."),
                ephemeral=True)
            return

        if uid != OWNER_ID and uid in blacklist:
            await interaction.response.send_message(
                view=_err("Access Denied", "You are not permitted to use this bot."), ephemeral=True)
            return

        if not file.filename.lower().endswith(".zip"):
            await interaction.response.send_message(
                view=_err("Wrong File Type", "Please upload a **`.zip`** file."), ephemeral=True)
            return

        if file.size and file.size > _BATCH_MAX_ZIP_B:
            await interaction.response.send_message(
                view=_err("File Too Large",
                    f"Zip is {_fmt_bytes(file.size)}. Max {_BATCH_MAX_ZIP_MB} MB."),
                ephemeral=True)
            return

        if not await _require_interaction_channel_access(interaction, interaction.response.send_message):
            return

        disabled_layers, bad_layers = _parse_layers(layers)
        if bad_layers:
            valid_list = ", ".join(sorted(_VALID_LAYERS))
            await interaction.response.send_message(
                view=_err("Invalid Layer(s)",
                    f"Unknown layer(s): {', '.join(f'`{b}`' for b in bad_layers)}\n\n"
                    f"Valid names: `{valid_list}`"),
                ephemeral=True)
            return

        level_num = LEVEL_MAP.get(level.lower(), 1)
        await interaction.response.send_message(view=_processing("Downloading zip…"))

        async def _edit(**kwargs):
            try:
                return await interaction.edit_original_response(**kwargs)
            except Exception as ex:
                print(f"[BATCH] edit error: {ex!r}")

        try:
            zip_bytes = await asyncio.to_thread(_download, file.url)
        except Exception as e:
            await _edit(view=_err("Download Failed", f"`{e!r}`"))
            return

        try:
            zf = zipfile.ZipFile(io.BytesIO(zip_bytes))
        except zipfile.BadZipFile:
            await _edit(view=_err("Invalid Zip", "The file could not be opened as a zip archive."))
            return

        entries = [
            n for n in zf.namelist()
            if not n.endswith("/") and n.lower().endswith((".lua", ".txt"))
        ]
        if not entries:
            await _edit(view=_err("No Scripts Found", "The zip contains no `.lua` or `.txt` files."))
            return
        if len(entries) > _BATCH_MAX_FILES:
            await _edit(view=_err("Too Many Files",
                f"Found **{len(entries)}** scripts. Max per batch is **{_BATCH_MAX_FILES}**."))
            return

        await _edit(view=_processing(f"Obfuscating {len(entries)} script(s)…"))

        os.makedirs(UPLOADS_DIR,    exist_ok=True)
        os.makedirs(OBFUSCATED_DIR, exist_ok=True)

        ok_names: list[str] = []
        fail_log: list[str] = []
        out_buf  = io.BytesIO()

        with zipfile.ZipFile(out_buf, "w", compression=zipfile.ZIP_DEFLATED) as out_zip:
            for entry_name in entries:
                name = os.path.basename(entry_name) or entry_name
                try:
                    raw = zf.read(entry_name)
                except Exception as e:
                    fail_log.append(f"`{name}` — read error: {e!r}")
                    continue

                tok     = secrets.token_hex(10)
                in_path  = os.path.join(UPLOADS_DIR,    f"batch_{tok}.lua")
                out_path = os.path.join(OBFUSCATED_DIR, f"batch_{tok}_out.lua")

                try:
                    with open(in_path, "wb") as fh:
                        fh.write(raw)
                except OSError as e:
                    fail_log.append(f"`{name}` — write error: {e!r}")
                    continue

                ok2, info = await asyncio.to_thread(obfuscate_file, in_path, out_path, level_num, disabled_layers)

                try:
                    if os.path.exists(in_path): os.remove(in_path)
                except OSError:
                    pass

                if not ok2:
                    fail_log.append(f"`{name}` — {info[:120]}")
                    try:
                        if os.path.exists(out_path): os.remove(out_path)
                    except OSError:
                        pass
                    continue

                ok_names.append(name)
                out_name_in_zip = f"obf_{name}"
                try:
                    out_zip.write(out_path, out_name_in_zip)
                except Exception:
                    pass
                try:
                    if os.path.exists(out_path): os.remove(out_path)
                except OSError:
                    pass

        out_buf.seek(0)

        level_label = LEVEL_NAMES.get(level_num, str(level_num))
        summary_lines = [
            f"**{len(ok_names)}/{len(entries)}** scripts obfuscated successfully.",
            f"**Level:** {level_label}",
            "",
        ]
        if fail_log:
            summary_lines.append(f"**Failed ({len(fail_log)}):**")
            summary_lines += fail_log[:10]
            if len(fail_log) > 10:
                summary_lines.append(f"…and {len(fail_log) - 10} more.")

        zip_filename = f"kiri_batch_{secrets.token_hex(6)}.zip"
        try:
            await interaction.user.send(
                content="\n".join(summary_lines),
                file=discord.File(out_buf, filename=zip_filename),
            )
            await _edit(view=_ok("Batch Complete",
                f"**{len(ok_names)}/{len(entries)}** scripts obfuscated.\n"
                f"Results sent to your DMs."))
        except discord.Forbidden:
            out_buf.seek(0)
            await _edit(
                content="\n".join(summary_lines),
                view=None,
                attachments=[discord.File(out_buf, filename=zip_filename)],
            )

    # ── .testobf ───────────────────────────────────────────────────────────────
    @commands.hybrid_command(name="testobf", description="Run a smoke-test of the obfuscation pipeline (owner only)")
    async def cmd_testobf(self, ctx: commands.Context) -> None:
        if ctx.author.id != OWNER_ID:
            await ctx.reply(mention_author=False, view=_err("Permission Denied", "Owner only."), ephemeral=True)
            return

        processing_msg = await ctx.reply(mention_author=False, view=_processing("Running smoke test…"))

        TEST_SCRIPT = b'local x = 1 + 2\nprint("smoke:", x)\nreturn x\n'

        os.makedirs(UPLOADS_DIR,    exist_ok=True)
        os.makedirs(OBFUSCATED_DIR, exist_ok=True)
        in_path  = os.path.join(UPLOADS_DIR,    "_testobf_smoke.lua")
        out_path = os.path.join(OBFUSCATED_DIR, "_testobf_smoke_out.lua")

        try:
            with open(in_path, "wb") as fh:
                fh.write(TEST_SCRIPT)
        except OSError as e:
            await processing_msg.edit(view=_err("Smoke Test Failed", f"Could not write temp file: `{e!r}`"))
            return

        t0 = time.monotonic()
        ok, info = await asyncio.to_thread(obfuscate_file, in_path, out_path, 1)
        elapsed  = time.monotonic() - t0

        for p in (in_path, out_path):
            try:
                if os.path.exists(p): os.remove(p)
            except OSError:
                pass

        if ok:
            await processing_msg.edit(view=_ok(
                "Smoke Test Passed",
                f"Pipeline is healthy.\n**Lua binary:** `{LUA_BIN}`\n**Time:** `{elapsed:.2f}s`",
            ))
        else:
            await processing_msg.edit(view=_err("Smoke Test Failed", f"```\n{info[:1800]}\n```"))


async def setup(bot: commands.Bot) -> None:
    await bot.add_cog(ObfuscateCog(bot))
