# Project: Kiri — Lua Obfuscation Discord Bot

## Overview
A Discord bot (Python) named **Kiri** (`1.0.0 beta`) that takes
user-uploaded Lua scripts and returns obfuscated Lua. Targets Roblox script
executors (Delta, Codex, Synapse X, KRNL, Fluxus, Wave), FiveM, Lua 5.1, and
LuaJIT runtimes. Protection is "heavy"; size/speed tradeoffs are acceptable.

## File Structure

```
bot.py                     — Main Discord bot (discord.py 2.x)
obfuscate.lua              — Obfuscator entry point (runs in Lua 5.4)
obfuscator/
  lexer.lua                — Lua 5.1 / Luau tokenizer
  parser.lua               — Recursive-descent parser → AST
  ast/
    init.lua               — Thin orchestrator: requires and applies all 4 AST passes in order
    common.lua             — Shared RNG + AST node constructors (used by all 4 passes)
    dead_code.lua          — Pass 1: "if false then…end" dead blocks at every block start
    fracture.lua           — Pass 2: a+b→(a+P)+(b-P), negate comparisons randomly
    rename.lua             — Pass 3: alpha-rename every local/param/loop var → _XXXXXXXX
    flatten.lua            — Pass 4: while/state-machine CF flattening (local hoisting,
                                     up to 15 stmts, recurses into all compound bodies)
  vm/
    compiler.lua           — AST → custom stack-based bytecode (canonical opcodes)
    source.lua             — Inlined interpreter source (Lua text) + OP table
    codegen.lua            — Bytecode serialization, encryption, loader assembly
    transforms.lua         — Post-compile bytecode transforms: junk, opaque preds, shuffling
  loader/
    init.lua               — Orchestrates all loader-level passes in order
    anti_tamper.lua        — Anti-tamper gate (18 checks, C1–C18)
    blob.lua               — Packed blob assembly + multi-chunk encoding
    minifier.lua           — Single-pass whitespace/comment stripper
    names.lua              — Per-build name cipher (NAME_DS / enc_name)
    vm_patch.lua           — VM scrambling: handler shuffle + dispatch table split
bin/
  lua5.4                   — bundled Lua 5.4.3 binary (fallback if not on PATH)
  darklua                  — darklua v0.19.0 binary (linux-x86_64)
test_scripts/              — 12 Luau test files for manual QA
darklua_full.json          — darklua config: minify + rename (full mode)
darklua_rename.json        — darklua config: rename variables only
darklua_clean.json         — darklua config: Luau compat (strip types, compound ops, etc.)
darklua_shrink.json        — darklua config: clean + dead-code removal + constant folding
Procfile                   — Railway/Heroku start command
railway.toml               — Railway deployment config (nixpacks builder)
requirements.txt           — Python deps: discord.py>=2.3, requests>=2.31
bot.sqlite3                — SQLite database (runtime, not committed to git)
uploads/                   — Temp dir for incoming scripts (cleaned after each job)
obfuscated/                — Temp dir for output files (cleaned after upload)
```

## Architecture

### Discord bot (`bot.py`)
- **discord.py 2.x** with `message_content` + `members` intents.
- Accepts `.lua`, `.luau`, `.txt` uploads, 2 MB cap per file.
- **Only the first attachment** in a message is processed.
- File uploads are passed to `lua5.4 obfuscate.lua <tmppath>` (resolved via `shutil.which` at startup) via
  `subprocess.run` with a stripped env (only `PATH`/`HOME`), **90 s timeout**,
  args list (no shell injection possible), and OS-level resource limits.
- Subprocess stdout is redirected straight to an output file fd (not PIPE) to
  avoid OS pipe-buffer truncation for large outputs. `obfuscate.lua` calls
  `io.stdout:flush()` as a belt-and-suspenders measure.
- User-controlled bytes never become Lua source — they live in a tmp file.
  Author IDs are sanitized with `[^A-Za-z0-9_.-]` → `_` before use as filenames.
- Downloads are restricted to Discord CDN domains via `_ALLOWED_DOWNLOAD_HOSTS`
  allowlist (prevents SSRF).
- Blocking IO (download + subprocess) runs in `asyncio.to_thread` so the
  gateway never stalls.
- All failure paths reply with a human-readable Components V2 view and log to
  stdout. No silent `except: pass`.
- Uses **Discord Components V2** (`discord.ui.LayoutView` / `Container` /
  `TextDisplay` / `Separator` / `Section` / `Thumbnail`) — not legacy embeds.

### Bot name & branding
| Constant | Value |
|---|---|
| `BOT_NAME` | `"Kiri"` |
| `VERSION` | `"1.0.0 beta"` |
| `EMBED_COLOR` | `0xA855F7` (purple) |

### Environment selector
`_BOT_ENV` (`"test"` / `"prod"`) selects which animated emoji set is used.
Change to `"prod"` before deploying the public release.

### Commands
All commands are **hybrid** (prefix + slash) unless noted.
Prefix characters: `.` and `!`

| Command | Access | Description |
|---|---|---|
| `.obf [level] [perm] [preserve]` / `/obfuscate` | All | Obfuscate an attached `.lua`/`.luau`/`.txt` file or pasted code block |
| `.darklua [mode] [perm] [preserve]` / `/darklua` | Premium | Pre-process with darklua (5 modes), then optionally obfuscate |
| `.help` / `/help` | All | How to use the bot |
| `.cmds` / `/cmds` | All | Full command list |
| `.ping` / `/ping` | All | Show gateway latency |
| `.stats` / `/stats` | All | Session statistics (uptime, success/fail counts) |
| `.info` / `/info` | All | About the obfuscator |
| `.usage` / `/usage` | All | Your daily usage and cooldown |
| `.myinfo` / `/myinfo` | All | Your account status — title shows your username |
| `.redeem <key>` / `/redeem` | All | Redeem a premium key |
| `/genkey [days] [uses]` | Owner | Generate a premium key |
| `/revokekey <key>` | Owner | Revoke / delete a key |
| `/listkeys` | Owner | List all keys |
| `/checkuser <user>` | Owner | Full DB profile of any user |
| `/userlist` | Owner | All users sorted by today's usage |
| `/gift <user> <credits>` | Owner / Premium | Gift extra daily uses (12h cooldown for premium) |
| `/whitelist <user> [role]` | Owner | Whitelist a user (optionally assign a role) |
| `/unwhitelist <user>` | Owner | Remove from whitelist |
| `/blacklist <user>` | Owner | Blacklist a user |
| `/unblacklist <user>` | Owner | Remove from blacklist |
| `/listwhitelist` | Owner | View whitelist |
| `/listblacklist` | Owner | View blacklist |
| `/reset` | Owner | Wipe all DB data (requires typing `CONFIRM`) |
| `.testobf` / `/testobf` | Owner | Smoke-test the obfuscation pipeline |
| `.maintenance <on/off>` / `/maintenance` | Owner | Toggle maintenance mode (sets bot to DND status) |

### Obfuscation levels
| Level | Name | Exposed to users |
|---|---|---|
| 1 | Basic | All users (free) |
| 3 | Ultra | Premium only |

Level 2 ("Strong") exists in the transforms code but is not exposed in `LEVEL_MAP`.

### Preserve filename option
Premium users and the Owner can request the output file to keep the original filename
(prefixed with `obfuscated-` or `darklua-`) instead of a random hash.

| Method | How |
|---|---|
| Prefix `.obf` | Add `preserve`, `keepname`, `name`, or `pn` token |
| Prefix `.darklua` | Same tokens |
| Slash `/obfuscate` | `preserve_name: True` parameter |
| Slash `/darklua` | `preserve_name: True` parameter |

Free users who attempt to use it receive a "Premium Required" error.
Code-block inputs (no attached file) produce `obfuscated-code_block.lua`.
Special characters in the original filename are sanitized to `_`.

### Rate limiting & limits (free users)
| Setting | Value |
|---|---|
| `BASE_DAILY_LIMIT` | 5 obfuscations / day |
| `COOLDOWN_SECS` | 300 s (5 min) between obfuscations |
| `OBFUSCATE_TIMEOUT` | 90 s subprocess timeout |
| `DARKLUA_TIMEOUT` | 30 s darklua subprocess timeout |
| `MAX_INPUT_BYTES` | 2 MB |
| `DOWNLOAD_TIMEOUT` | 15 s |
| `TEMP_STORAGE_TTL` | 15 min file expiration |
| `GIFT_COOLDOWN_SECS` | 43200 s (12 h) gift cooldown for premium users |

Premium users (whitelist or valid key) bypass daily limit and cooldown.
Owner bypasses everything.

### File delivery
- **Temporary (default):** Output uploaded to `STORAGE_TEMP_CH`; a download
  link is sent to the user. After `TEMP_STORAGE_TTL` (15 min) the storage
  message is deleted and the success message is edited to show "File Expired".
- **Permanent (`.obf perm` / `permanent:True`):** Output uploaded to `STORAGE_PERM_CH` with
  metadata embed; link is permanent. A persistent **Delete** button
  (`_PermDeleteButton`, DynamicItem `perm_del:<msg_id>:<ch_id>`) lets the owner
  remove the entry later; clicking it strikes through the "Click Here" link in
  the success message.
- Darklua output uses its own channels (`DARKLUA_STORAGE_TEMP_CH` /
  `DARKLUA_STORAGE_PERM_CH`) with the same temp/permanent logic.
- In DMs the result is sent/edited in the same DM. In servers the result goes
  to the user's DMs and a "Check your DMs" notice is posted in the channel.

### Maintenance mode
`.maintenance on` / `.maintenance off` (Owner only):
- **On:** stops the `_rotate_status` task, sets bot presence to **DND** with
  activity "🔧 Under Maintenance". All obfuscation and darklua requests from
  non-owners are blocked with a maintenance notice.
- **Off:** restores **Online** status and restarts the status rotation task.
- Duplicate-state warnings: toggling the same state twice sends an ephemeral warning.

### Malicious script detection
Before every obfuscation (skipped for owner), `_scan_malicious()` scans the
uploaded script bytes against `_MALICIOUS_PATTERNS` (regex list). Matches
include: Discord/Slack webhook URLs, executor HTTP APIs, filesystem APIs,
clipboard access, hardcoded bot tokens, and remote loadstring patterns.

On a hit:
- The user is silently auto-blacklisted.
- A generic "Obfuscation Failed" error is shown (no indication they were flagged).
- A review card is posted to `MALICIOUS_LOG_CH` with the original script attached.

The malicious log card has three owner-only persistent action buttons:
- **Safe Script** (`_MalSafeButton`) — unblacklists the user, obfuscates the
  script, uploads to `STORAGE_PERM_CH`, and DMs the result to the user.
- **Ban** (`_MalBanButton`) — guild-bans the user and ensures they are blacklisted.
- **Download** — link button to the flagged script.

### Error logging channel
When an obfuscation fails, the bot automatically posts to `ERROR_LOG_CH`:
- The original script is attached to the message.
- A ComponentsV2 card shows filename, user, level, full error output, and a
  **🔴 Pending** status field.
- Four buttons in an ActionRow:

| Button | Style | Access | Behaviour |
|---|---|---|---|
| **Download** | Link | Everyone | Opens the attached failed script |
| **Reobfuscate** | Blue | Owner | Re-downloads the script, retries obfuscation, uploads result to `STORAGE_PERM_CH`, sends ephemeral link, updates status to 🟢 Resolved (Reobfuscated) |
| **Resolve** | Green | Owner | Updates status to ✅ Resolved |
| **Not Working** | Grey | Owner | Updates status to ⚫ Not Working |

All three action buttons are persistent `DynamicItem`s — they survive bot
restarts. Non-owners receive an ephemeral "Permission Denied" response.

Status updates use `LayoutView.from_message()` + regex replacement on the
TextDisplay containing `**Status:**`.

### Error message formatting
`_prettify_obf_error(raw)` converts raw subprocess error output into a
user-friendly message:
- Strips `/nix/store/...` path prefixes and Lua file locations from the first
  error line.
- Classifies parse errors (line number + detail + contextual hint), runtime
  errors, stack overflows, and OOM.
- Falls back to the cleaned first line for anything unrecognised.
- The full raw stacktrace is still stored in the error log card for debugging.

### Storage channel IDs (hardcoded)
| Variable | Channel ID |
|---|---|
| `STORAGE_TEMP_CH` | `1481426451382141102` |
| `STORAGE_PERM_CH` | `1489915291008893111` |
| `ERROR_LOG_CH` | `1491982106673418352` |
| `MALICIOUS_LOG_CH` | `1504373888040046623` |
| `DARKLUA_STORAGE_TEMP_CH` | `1504658346425450667` |
| `DARKLUA_STORAGE_PERM_CH` | `1504658727331168487` |
| `ALLOWED_BOT_CHANNELS` | `{1490180886690271235, 1156411899378946080, 1497172349458583562}` |

### Database (`bot.sqlite3`)
SQLite via `sqlite3` stdlib. Loaded into in-memory dicts on startup; writes go
to both the dict and the DB immediately. All queries use parameterised
placeholders (`?`) — no string interpolation.

| Table | Key columns | Purpose |
|---|---|---|
| `whitelist` | `uid`, `added_by`, `added_at`, `role_id` | Permanent premium users |
| `blacklist` | `uid`, `added_by`, `added_at` | Banned users |
| `user_data` | `uid`, `count`, `date`, `cooldown_until`, `bonus`, `premium_until`, `gift_cooldown_until` | Per-user usage tracking |
| `keys` | `key`, `duration_days`, `issued_by`, `issued_at`, `expires`, `max_uses`, `use_count`, `redeemed_by` | Premium key redemption |
| `stats` | `key`, `value` | Persistent success/failure counters |

Key format: `XXXX-XXXX-XXXX-XXXX` (hex digits). Supports multi-use keys
(`max_uses > 1`) and never-expiring keys (`no_expire=True`, stored as `expires=0`).

### Security hardening
| Defence | Implementation |
|---|---|
| No shell injection | `subprocess.run(..., shell=False)` — args always a list; user bytes never reach the command line |
| Subprocess resource limits | `preexec_fn=_subprocess_limits` sets OS-level caps: 512 MB RLIMIT_AS, CPU = timeout+30s, 32 MB RLIMIT_FSIZE |
| Download SSRF prevention | `_download()` validates URL host against `_ALLOWED_DOWNLOAD_HOSTS` (Discord CDN only) before fetching |
| Filename sanitisation | Author IDs and preserved filenames stripped to `[A-Za-z0-9_.-]` before use as path components |
| SQL injection prevention | All DB queries use `?` parameterised placeholders |
| Env isolation | Subprocess inherits only `PATH`/`HOME` — no tokens, secrets, or Replit env vars leak into Lua |
| Input size cap | 2 MB hard limit on uploaded scripts; output capped at 32 MB by RLIMIT_FSIZE |
| Blacklist enforcement | Blacklisted users are blocked at `on_message` (prefix commands) AND at the top of `do_obfuscate` / `slash_darklua` (slash commands) |
| DynamicItem owner check | All owner-only persistent buttons verify `interaction.user.id == OWNER_ID` before acting |
| Malicious script scan | Scripts are scanned for webhook exfiltration, remote execution, and token patterns before processing |

### Environment variables / secrets
| Variable | Required | Description |
|---|---|---|
| `DISCORD_TOKEN` | Yes | Bot token |
| `OWNER_ID` | No | Owner Discord user ID (default: `1105785810789347399`) |
| `OBFUSCATE_CHANNEL_ID` | No | Restrict obfuscation to a single channel |
| `BOT_DB_PATH` | No | Override SQLite path (default: `bot.sqlite3`) |

### Workflow
Command:
```
PYTHONPATH=/home/runner/workspace/.pythonlibs/lib/python3.11/site-packages python3.11 bot.py
```
`PYTHONPATH` is set explicitly because `.replit` forces a broken venv on PATH.

### Deployment (Railway)
`Procfile`:
```
web: python bot.py
```
`railway.toml` uses `nixpacks` builder, healthcheck on `/`, always-restart policy.

---

## Obfuscator (Lua, runs in Lua 5.4)

### Entry point (`obfuscate.lua`)
Reads the user script path from `arg[1]` and the obfuscation level from `arg[2]`,
runs the full compile pipeline, and writes the loader to stdout.

### Obfuscation pipeline
1. User Lua/Luau source → tokens (`lexer.lua`) → AST (`parser.lua`).
2. **AST-level transforms** (`obfuscator/ast/init.lua` orchestrates four passes):
   - Dead code injection — `if false then … end` blocks (`dead_code.lua`)
   - Expression fracturing — `a+b → (a+P)+(b-P)`, negated comparisons (`fracture.lua`)
   - Local renaming — `_XXXXXXXX` hex identifiers (`rename.lua`)
   - Control-flow flattening — while/state dispatcher for all block types (`flatten.lua`)
3. AST → custom bytecode proto tree (`compiler.lua`): consts, child protos,
   code, `num_params`, vararg flag.
4. Proto serialized to a binary stream (`codegen.lua`) with **per-build random
   tag bytes** (no recognizable ASCII separators) and 4-byte LE length prefixes.
   Each string constant is encrypted individually with a random per-string salt
   + a per-build master key, so even after format-decoding the constant pool,
   strings are still ciphertext `{__fld_e__=cipher, __fld_s__=salt}` markers.
   Each instruction's operand bytes are XOR'd with a rolling mask derived
   from `opx_seed * i` (position-dependent), making the encoding unique per
   instruction index. Operands are stored as **24-bit signed** values (bias
   8 388 608, range −8 388 608..8 388 607) — wide enough for large scripts at
   level 3.
5. Whole stream XOR'd with one random key, then RC4'd with a second.
   Level 3 adds a third independent XOR pass with a 32-byte key.
6. **Junk instruction injection** (`transforms.lua`). Stack-neutral
   `LOADNIL`/`LOADBOOL+POP` pairs are scattered through each function body.
   All jump offsets are recomputed after insertion.
7. **Opaque predicate injection.** Dead branches using always-true invariants
   (`K == K`, `pos >= 0`, `K*K >= 0`, etc.) followed by a `JMPT` that skips a
   dead body. Dead bodies contain stack-neutral instruction sequences that look
   real to a naive devirtualizer. Runs before block shuffling so predicate and
   dead-branch blocks land at arbitrary distances in the output.
8. **Basic-block shuffling.** Function bodies split into basic blocks, blocks
   2..N shuffled, explicit JMPs replace former fall-throughs, offsets recomputed.
9. **Per-build opcode permutation (Luraph-style).** 49 canonical opcodes remapped
   to a per-build random permutation of distinct integers in **[100..220]** (fits
   in one byte). The VM dispatch table and `source.lua` gsub'd in lockstep. Two
   builds of the same input produce completely different opcode numbers.
10. **Per-build instruction slot permutation.** The four instruction fields
    (opcode, operand-A, operand-B, operand-C) are assigned to random positions
    `[1..4]` per build (`SLOT_OP`, `SLOT_A`, `SLOT_B`, `SLOT_C`). Decoder and
    VM dispatch both reference the same permutation constants, so each build has
    a unique instruction layout.
11. **VM scrambling** (`loader/vm_patch.lua`). Two additional passes applied to
    the inlined interpreter source after opcode/slot permutation:
    - **Handler block reordering:** all 49 `dpt[K]=function()…end` handler blocks
      are Fisher-Yates shuffled so they appear in a random order in every build.
    - **Dispatch table split:** the central dispatch table `DPT` is split into
      2–4 per-build sub-tables. The VM lookup is rewritten as
      `DTABS[(op % N) + 1][op]`, making the dispatch loop opaque to static analysis.
12. **Packed blob.** Encrypted bytes + both keys + master key packed into one
    numeric table literal. Three randomization layers: (i) shuffled component
    order; (ii) random padding bytes per component; (iii) additive polynomial
    mask (linear/quadratic/cubic) + per-build LCG stream cipher. The gate
    accumulator `g` is baked into the polynomial's constant term.
13. **Multi-chunk blob encoding.** Masked blob split into 2–4 chunks, each with
    its own shuffled 64-char 6-bit alphabet (from printable ASCII). Each chunk
    is independently encoded to an opaque string literal.
14. **Anti-tamper gate** (`loader/anti_tamper.lua`). Runtime-agnostic,
    accumulator-based. 18 checks total (C1–C18): pcall is a C-closure, error
    round-trip, relative-line anti-beautifier (`currentline - linedefined ≤ 20`),
    `string.dump` succeeds on a Lua fn and fails on 9 C-stdlib slots
    (byte/sub/chr/concat/unpack/tostring/type/pcall/error), Roblox `__namecall`
    metatable integrity, `_G.pcall == upvalue pcall`, `rawget` pcall match,
    Roblox Enum completeness (SizeConstraint), `typeof(RBXScriptConnection)`,
    `type()` override detection, spy-env `__newindex` detection, fenv metatable
    check. All stdlib names resolved via `NAME_DS()`/`enc_name()` — a per-build
    6-bit alphabet + byte offset cipher; zero literal occurrences of `dump`,
    `gethook`, `pcall`, `currentline`, `getrawmetatable`, etc. in the output.
15. **Loader-level opaque predicates.** Always-true wrappers and always-false
    dead blocks injected into the preamble and post-gate using per-build
    polynomial identity predicates (`A^2+1>0`, `A~=A`, etc.) via `obf_num`.
16. **Junk locals preamble.** 14–56 junk locals per build (scaled by level),
    distributed among the real preamble slots with indistinguishable names from
    the same per-build shuffled pool.
17. **K() decrypt-once cache** (`__kcache__`). Each string constant decrypted at
    most once per VM instance via a `CHAR[byte]` lookup + `table.concat`.
18. **Sandboxed VM environment.** The VM receives `setmetatable({}, {__index=_ENV})`
    as its global table so that local variable writes from the VM don't pollute
    the real `_ENV`. Key globals (`print`, `warn`, `error`, `tostring`, `pcall`)
    are explicitly copied from the real env via `rawget`.
19. **Final minification** (`loader/minifier.lua`). The assembled loader source is
    stripped of all whitespace and comments (single-pass minifier) before being
    written to stdout.

### Obfuscation level (transforms density)
| Level | Name | Junk density | Opaque pred density | Junk locals | Blob mask |
|---|---|---|---|---|---|
| 1 | Basic | ~25% | ~17% | 14–22 | linear/quadratic |
| 2 | Strong | ~40% | ~25% | 38–56 | bias toward cubic | *(not exposed)* |
| 3 | Ultra | ~50% | ~33% | 38–56 | always cubic, 48–128 byte padding | |

### Darklua pre-processing (`darklua` binary, v0.19.0)
Premium-only feature. Runs darklua on the user's script before passing it to
the obfuscator. Five modes:

| Mode | Prefix | Config file | Rules applied |
|---|---|---|---|
| `minify` | default | *(built-in subcommand)* | strip comments, compress whitespace |
| `rename` | `rename` / `r` | `darklua_rename.json` | rename variables only |
| `clean` | `clean` / `c` | `darklua_clean.json` | remove_types, remove_compound_assignment, remove_interpolated_string, remove_if_expression, remove_nil_declaration, remove_empty_do |
| `shrink` | `shrink` / `s` | `darklua_shrink.json` | all clean rules + compute_expression, convert_index_to_field, filter_after_early_return, remove_unused_variable, remove_unused_if_branch, remove_function_call_parens, group_local_assignment, convert_local_function_to_assign, remove_method_definition |
| `full` | `full` / `f` | `darklua_full.json` | minify + rename_variables |

All modes support `perm` (or `permanent:True` in slash) to store output permanently.
Premium/Owner users can add `preserve` (or `preserve_name:True`) to keep the original filename.

Output stored in `DARKLUA_STORAGE_TEMP_CH` (temp) or `DARKLUA_STORAGE_PERM_CH`
(permanent). The result card includes a persistent **Obfuscate** button
(`_DarkluaObfButton`) that re-downloads the darklua output and passes it
through the full obfuscation pipeline.

### Luau syntax support
Lexer + parser accept Luau-flavored input transparently, stripping/desugaring
to Lua 5.1 before the bytecode compiler:
- `_` digit separators, `0b...` binary literals
- Compound assignment `+= -= *= /= %= ^= ..= //=`
- Floor division `//` → `math.floor(a / b)`
- Type annotations and type aliases stripped silently
- `continue` statement (contextual keyword, compiles to a patched JMP)
- `if` expression desugared to IIFE
- `\u{XXXX}` and `\z` string escapes
- Backtick string interpolation `` `hello {expr}` ``
- Generalized iteration `for k, v in t do` (ITERWRAP opcode)
- Vararg/call spread in table literals (`MARK` + `SETLIST_MULTI`)
- Method calls with spread args (unified `emit_mcall` helper)
- Boolean `false` preservation in GETLOCAL (explicit if/else, not ternary trap)

### Not yet supported
- `goto` / labels (Lua 5.2+)
- `typeof()` emitted verbatim (works on Roblox/executors, fails on plain Lua)
- Lua 5.3+ integer/float distinction (values are plain Lua numbers)

### Why this beats common dumpers
- **`loadstring`-hooking:** Output never reconstructs Lua source at runtime.
- **MANGONINI stdlib-hooking:** Active detection (C vs Lua fn via `string.dump`)
  + all decode/decrypt uses only table indexing and arithmetic, no stdlib calls.
- **Galactic format-recognition:** Tag bytes randomized per build; strings stay
  encrypted in the constant pool until moment of use.
- **Handler-tracing:** VM handler blocks appear in random order every build;
  dispatch table is split into multiple sub-tables with a modulo selector.

### Test scripts (`test_scripts/`)
12 Luau scripts covering: basic syntax, advanced features, OOP, game logic,
call combos, for-in with calls/tables, generalized iteration, method call
spread, miscellaneous, Roblox patterns, string interpolation, Unicode.

---

## User preferences
