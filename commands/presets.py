"""Preset management slash-command group (/preset save|list|delete)."""

from __future__ import annotations

import discord
from discord.ext import commands
from discord import app_commands

from bot import (
    OWNER_ID,
    _ok, _err, _warn,
    is_premium,
    _PRESET_LIMIT_FREE, _PRESET_LIMIT_PREMIUM,
    _VALID_LAYERS, _parse_layers,
    _preset_limit, _preset_list, _preset_get, _preset_count, _preset_save,
    _preset_delete_one,
)


# ── Autocomplete ───────────────────────────────────────────────────────────────
async def _preset_autocomplete(interaction: discord.Interaction, current: str):
    rows = _preset_list(interaction.user.id)
    return [
        app_commands.Choice(name=r["name"], value=r["name"])
        for r in rows if current.lower() in r["name"].lower()
    ][:25]


# ── /preset command group ──────────────────────────────────────────────────────
_preset_group = app_commands.Group(name="preset", description="Save and manage obfuscation presets")


@_preset_group.command(name="save", description="Save your current settings as a named preset")
@app_commands.describe(
    name="Preset name (max 32 characters)",
    level="Obfuscation level to save",
    expiration="File expires after 15 min (default: on)",
    preserve_name="Keep original filename — premium only",
    layers="Layers to disable (comma-separated): rename, deadcode, flatten, fracture, junk, opaque, shuffle",
)
@app_commands.choices(level=[
    app_commands.Choice(name="Basic (free)",          value="basic"),
    app_commands.Choice(name="Ultra (premium only)",  value="ultra"),
])
async def preset_save(
    interaction: discord.Interaction,
    name:          str,
    level:         str  = "basic",
    expiration:    bool = True,
    preserve_name: bool = False,
    layers:        str | None = None,
):
    uid  = interaction.user.id
    name = name.strip()[:32]
    if not name:
        await interaction.response.send_message(
            view=_err("Invalid Name", "Preset name cannot be empty."), ephemeral=True)
        return
    if level == "ultra" and uid != OWNER_ID and not is_premium(uid):
        await interaction.response.send_message(
            view=_err("Premium Required", "**Ultra** level is a premium feature."), ephemeral=True)
        return
    is_update = _preset_get(uid, name) is not None
    if not is_update:
        count = _preset_count(uid)
        limit = _preset_limit(uid)
        if count >= limit:
            hint = "" if is_premium(uid) else (
                f"\n\nFree users can save up to **{_PRESET_LIMIT_FREE}** presets. "
                f"Premium users get up to **{_PRESET_LIMIT_PREMIUM}**."
            )
            await interaction.response.send_message(
                view=_warn("Preset Limit Reached", f"You already have **{count}/{limit}** presets.{hint}"),
                ephemeral=True)
            return
    layers_str, bad_layers = _parse_layers(layers)
    if bad_layers:
        valid_list = ", ".join(sorted(_VALID_LAYERS))
        await interaction.response.send_message(
            view=_err("Invalid Layer(s)",
                f"Unknown layer(s): {', '.join(f'`{b}`' for b in bad_layers)}\n\n"
                f"Valid names: `{valid_list}`"),
            ephemeral=True)
        return
    _preset_save(uid, name, level, expiration, preserve_name, layers_str)
    lbl    = "Ultra" if level == "ultra" else "Basic"
    action = "Updated" if is_update else "Saved"
    layers_line = f"\n**Disabled Layers:** `{layers_str}`" if layers_str else ""
    await interaction.response.send_message(
        view=_ok(f"Preset {action}", (
            f"**Name:** `{name}`\n"
            f"**Level:** {lbl}\n"
            f"**Expiration:** {'On' if expiration else 'Off'}\n"
            f"**Preserve Name:** {'On (premium)' if preserve_name else 'Off'}"
            f"{layers_line}"
        )),
        ephemeral=True,
    )


@_preset_group.command(name="list", description="Show all your saved presets")
async def preset_list_cmd(interaction: discord.Interaction):
    uid  = interaction.user.id
    rows = _preset_list(uid)
    if not rows:
        await interaction.response.send_message(
            view=_warn("No Presets", "You have no saved presets.\nUse `/preset save <name>` to create one."),
            ephemeral=True)
        return
    limit = _preset_limit(uid)
    lines = []
    for r in rows:
        lbl = "Ultra" if r["level"] == "ultra" else "Basic"
        exp = "expires" if r["expiration"] else "permanent"
        pn  = " · preserve name" if r["preserve_name"] else ""
        dl  = f" · off: {r.get('layers', '')}" if r.get("layers") else ""
        lines.append(f"**`{r['name']}`** — {lbl} · {exp}{pn}{dl}")
    desc = "\n".join(lines) + f"\n\n{len(rows)}/{limit} presets used."
    await interaction.response.send_message(view=_ok("Your Presets", desc), ephemeral=True)


@_preset_group.command(name="delete", description="Delete a saved preset")
@app_commands.describe(name="Name of the preset to delete")
@app_commands.autocomplete(name=_preset_autocomplete)
async def preset_delete_cmd(interaction: discord.Interaction, name: str):
    if _preset_delete_one(interaction.user.id, name):
        await interaction.response.send_message(
            view=_ok("Preset Deleted", f"Preset **`{name}`** has been deleted."), ephemeral=True)
    else:
        await interaction.response.send_message(
            view=_err("Not Found", f"No preset named **`{name}`**."), ephemeral=True)


class PresetsCog(commands.Cog):
    """Cog wrapper — the actual commands live on _preset_group above."""

    def __init__(self, bot: commands.Bot) -> None:
        self.bot = bot


async def setup(bot: commands.Bot) -> None:
    await bot.add_cog(PresetsCog(bot))
