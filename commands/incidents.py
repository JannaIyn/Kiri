"""Incident management slash-command group (/incident post|update|resolve|list)."""

from __future__ import annotations

from datetime import datetime, timezone

import discord
from discord.ext import commands
from discord import app_commands

from bot import (
    OWNER_ID,
    _ok, _err, _embed,
    _get_incidents_from_db, _add_incident_to_db, _update_incident_in_db,
    _website_url,
)

# ── /incident command group ───────────────────────────────────────────────────
_incident_group = app_commands.Group(
    name="incident",
    description="Manage status-page incidents (owner only)",
)


@_incident_group.command(name="post", description="Post a new incident to the status page")
@app_commands.describe(
    title="Short title visible on the status page",
    description="What is happening and what is affected",
    severity="Impact level",
)
@app_commands.choices(severity=[
    app_commands.Choice(name="Info",     value="info"),
    app_commands.Choice(name="Warning",  value="warning"),
    app_commands.Choice(name="Critical", value="critical"),
])
async def incident_post(
    interaction: discord.Interaction,
    title: str,
    description: str,
    severity: app_commands.Choice[str] = "info",
) -> None:
    if interaction.user.id != OWNER_ID:
        await interaction.response.send_message(
            view=_err("Access Denied", "Only the bot owner can manage incidents."), ephemeral=True
        )
        return
    sev = severity.value if hasattr(severity, "value") else str(severity)
    iid = _add_incident_to_db(title, description, sev)
    website = _website_url()
    await interaction.response.send_message(
        view=_ok(
            "Incident Posted",
            f"**#{iid}** — {title}\n"
            f"Severity: `{sev}`  ·  Status: `investigating`\n\n"
            + (f"Visible at {website}/status" if website else "Visible on the status page."),
        ),
        ephemeral=True,
    )


@_incident_group.command(name="update", description="Update an incident's status or description")
@app_commands.describe(
    incident_id="Incident ID to update",
    status="New status",
    description="Updated description (leave blank to keep existing)",
)
@app_commands.choices(status=[
    app_commands.Choice(name="Investigating", value="investigating"),
    app_commands.Choice(name="Identified",    value="identified"),
    app_commands.Choice(name="Monitoring",    value="monitoring"),
    app_commands.Choice(name="Resolved",      value="resolved"),
])
async def incident_update(
    interaction: discord.Interaction,
    incident_id: int,
    status: app_commands.Choice[str],
    description: str | None = None,
) -> None:
    if interaction.user.id != OWNER_ID:
        await interaction.response.send_message(
            view=_err("Access Denied", "Only the bot owner can manage incidents."), ephemeral=True
        )
        return
    _update_incident_in_db(incident_id, status=status.value, body=description)
    await interaction.response.send_message(
        view=_ok("Incident Updated", f"Incident **#{incident_id}** → `{status.value}`."),
        ephemeral=True,
    )


@_incident_group.command(name="resolve", description="Mark an incident as resolved")
@app_commands.describe(incident_id="Incident ID to resolve")
async def incident_resolve(interaction: discord.Interaction, incident_id: int) -> None:
    if interaction.user.id != OWNER_ID:
        await interaction.response.send_message(
            view=_err("Access Denied", "Only the bot owner can manage incidents."), ephemeral=True
        )
        return
    _update_incident_in_db(incident_id, status="resolved")
    await interaction.response.send_message(
        view=_ok("Incident Resolved", f"Incident **#{incident_id}** marked as resolved."),
        ephemeral=True,
    )


@_incident_group.command(name="list", description="List recent status-page incidents")
@app_commands.describe(limit="Number of incidents to show (default 10, max 20)")
async def incident_list(
    interaction: discord.Interaction,
    limit: int = 10,
) -> None:
    if interaction.user.id != OWNER_ID:
        await interaction.response.send_message(
            view=_err("Access Denied", "Only the bot owner can view incidents."), ephemeral=True
        )
        return
    limit = max(1, min(limit, 20))
    incidents = _get_incidents_from_db(limit)
    if not incidents:
        await interaction.response.send_message(
            view=_ok("Incident List", "No incidents on record."),
            ephemeral=True,
        )
        return

    STATUS_EMOJI = {
        "investigating": "🔴",
        "identified":    "🟡",
        "monitoring":    "🔵",
        "resolved":      "🟢",
    }
    SEV_LABEL = {"info": "ℹ️", "warning": "⚠️", "critical": "🚨"}

    lines = []
    for inc in incidents:
        emoji = STATUS_EMOJI.get(inc["status"], "⚪")
        sev   = SEV_LABEL.get(inc["severity"], "")
        ts    = datetime.fromtimestamp(inc["created_at"], tz=timezone.utc).strftime("%b %d %H:%M UTC")
        lines.append(
            f"{emoji} {sev} **#{inc['id']}** — {inc['title']}\n"
            f"-# `{inc['status']}` · {ts}"
        )

    await interaction.response.send_message(
        view=_embed(
            f"Incident List ({len(incidents)})",
            "\n".join(lines),
        ),
        ephemeral=True,
    )


class IncidentsCog(commands.Cog):
    """Cog wrapper — the actual commands live on _incident_group above."""

    def __init__(self, bot: commands.Bot) -> None:
        self.bot = bot


async def setup(bot: commands.Bot) -> None:
    await bot.add_cog(IncidentsCog(bot))
