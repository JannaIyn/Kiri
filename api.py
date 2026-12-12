"""
Kiri — HTTP REST API
Served by uvicorn in a daemon thread alongside the Discord bot.
State dicts are passed in by reference from bot.py via init().
"""

import os
import re
import io
import time
import uuid
import base64
import zipfile
import collections
import tempfile
import asyncio
import urllib.parse
from typing import Optional

from fastapi import FastAPI, File, UploadFile, Form, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import JSONResponse, FileResponse, HTMLResponse, Response, RedirectResponse
from fastapi.staticfiles import StaticFiles
from starlette.middleware.base import BaseHTTPMiddleware

# ── App ────────────────────────────────────────────────────────────────────────
app = FastAPI(
    title="Kiri API",
    version="2.0.0",
    description="REST API for the Kiri Lua obfuscator. Authenticate with an `X-API-Key` header.",
    docs_url=None,
    redoc_url=None,
)

# ── GZip compression (min 1 KB) ───────────────────────────────────────────────
app.add_middleware(GZipMiddleware, minimum_size=1024)

# ── IP-based bad-auth rate limiter ────────────────────────────────────────────
# Tracks failed auth attempts per IP; blocks after 20 failures in 5 minutes
_BAD_AUTH_WINDOW  = 300          # seconds
_BAD_AUTH_LIMIT   = 20
_bad_auth: dict   = collections.defaultdict(list)   # ip -> [timestamps]

def _check_bad_auth(ip: str) -> bool:
    """Return True if IP is blocked (too many bad auth attempts)."""
    now = time.time()
    hits = _bad_auth[ip]
    _bad_auth[ip] = [t for t in hits if now - t < _BAD_AUTH_WINDOW]
    return len(_bad_auth[ip]) >= _BAD_AUTH_LIMIT

def _record_bad_auth(ip: str) -> None:
    _bad_auth[ip].append(time.time())

# ── Security middleware ─────────────────────────────────────────────────────────
_SOURCE_BLOCK = re.compile(
    r"(\.\.|%2e%2e|%2F%2e|%00|/obfuscator|/bot\.py|/bin/|\.sqlite|"
    r"obfuscate\.lua|/loader|/vm/|/ast/|\.git|/proc/|/etc/)",
    re.IGNORECASE,
)

_CSP = (
    "default-src 'self'; "
    "style-src 'self' https://fonts.googleapis.com 'unsafe-inline'; "
    "font-src https://fonts.gstatic.com; "
    "script-src 'self'; "
    "img-src 'self' data: https://cdn.discordapp.com; "
    "connect-src 'self'; "
    "frame-ancestors 'none'; "
    "base-uri 'self'; "
    "form-action 'self';"
)

# ── Discord OAuth config ────────────────────────────────────────────────────────
_DISCORD_CLIENT_ID     = os.environ.get("DISCORD_CLIENT_ID", "")
_DISCORD_CLIENT_SECRET = os.environ.get("DISCORD_CLIENT_SECRET", "")
_DISCORD_REDIRECT_URI  = os.environ.get("DISCORD_REDIRECT_URI", "")
_OAUTH_CONFIGURED      = bool(_DISCORD_CLIENT_ID and _DISCORD_CLIENT_SECRET and _DISCORD_REDIRECT_URI)

def _resolve_canonical_origin() -> str:
    base = os.environ.get("WEBSITE_URL", "").strip().rstrip("/")
    if base:
        return base
    if _DISCORD_REDIRECT_URI:
        parsed = urllib.parse.urlparse(_DISCORD_REDIRECT_URI)
        if parsed.scheme and parsed.netloc:
            return f"{parsed.scheme}://{parsed.netloc}"
    return ""

_CANONICAL_ORIGIN = _resolve_canonical_origin()
_CANONICAL_HOST   = urllib.parse.urlparse(_CANONICAL_ORIGIN).netloc.lower() if _CANONICAL_ORIGIN else ""

def _client_ip(request: Optional[Request]) -> str:
    if not request:
        return "unknown"
    cf_ip = request.headers.get("cf-connecting-ip", "").strip()
    if cf_ip:
        return cf_ip
    xff = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    if xff:
        return xff
    return request.client.host if request.client else "unknown"


class _SecurityMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        path = request.url.path

        # IP-based bad-auth block (checked before any route processing)
        ip = _client_ip(request)
        if _check_bad_auth(ip):
            return Response(
                '{"detail":"Too many failed requests. Try again later."}',
                status_code=429,
                media_type="application/json",
                headers={"Retry-After": str(_BAD_AUTH_WINDOW)},
            )

        # Block path traversal and source-file probing
        if _SOURCE_BLOCK.search(path):
            return Response("Forbidden", status_code=403, media_type="text/plain")

        # Redirect direct Railway domain browser visits to the canonical Cloudflare Pages URL
        if (
            _CANONICAL_ORIGIN
            and _CANONICAL_HOST
            and path != "/api/health/status"
            and request.method in ("GET", "HEAD")
            and not request.headers.get("x-api-key")
            and request.headers.get("x-kiri-proxy") != "pages"
        ):
            req_host = request.headers.get("host", "").lower()
            fwd_host = request.headers.get("x-forwarded-host", "").split(",")[0].strip().lower()
            is_local = req_host.startswith(("localhost", "127.0.0.1", "0.0.0.0"))
            if not is_local and req_host != _CANONICAL_HOST and fwd_host != _CANONICAL_HOST:
                qs = f"?{request.url.query}" if request.url.query else ""
                return RedirectResponse(url=f"{_CANONICAL_ORIGIN}{path}{qs}", status_code=302)

        # Maintenance mode: serve maintenance page for all page requests
        _page_paths = {"/", "/obfuscate", "/faq", "/tos", "/privacy",
                       "/changelog", "/account", "/api/docs", "/error", "/status"}
        if _get_maintenance and _get_maintenance():
            is_page = path in _page_paths or (
                not path.startswith("/api/") and
                not path.startswith("/assets/") and
                not path.startswith("/auth/")
            )
            if is_page:
                accept = request.headers.get("accept", "")
                if "text/html" in accept or not path.startswith("/api/"):
                    _maint = os.path.join(os.path.dirname(__file__), "website", "maintenance.html")
                    try:
                        with open(_maint, "r", encoding="utf-8") as _mf:
                            _mhtml = _mf.read()
                        return HTMLResponse(content=_mhtml, status_code=503)
                    except OSError:
                        return Response("Under maintenance. Try again shortly.", status_code=503, media_type="text/plain")

        response = await call_next(request)

        # Unique request ID for traceability
        response.headers["X-Request-ID"] = str(uuid.uuid4())

        # Security headers
        response.headers["X-Content-Type-Options"]        = "nosniff"
        response.headers["X-Frame-Options"]              = "DENY"
        # X-XSS-Protection: 0 disables the legacy IE XSS auditor which can
        # itself be exploited to suppress the browser's own XSS protections.
        # Modern browsers ignore it; setting "1; mode=block" is harmful on IE.
        response.headers["X-XSS-Protection"]             = "0"
        response.headers["Referrer-Policy"]               = "strict-origin-when-cross-origin"
        response.headers["Permissions-Policy"]            = "camera=(), microphone=(), geolocation=(), interest-cohort=()"
        response.headers["Content-Security-Policy"]       = _CSP
        response.headers["Strict-Transport-Security"]     = "max-age=63072000; includeSubDomains; preload"
        response.headers["Cross-Origin-Opener-Policy"]    = "same-origin"
        # COEP "require-corp" would block Discord CDN avatars (no CORP headers).
        # Omit COEP until all cross-origin resources are CORP/CORS-compatible.
        # response.headers["Cross-Origin-Embedder-Policy"]  = "require-corp"
        response.headers["Cross-Origin-Resource-Policy"]  = "same-origin"
        response.headers["X-Powered-By"]                  = "Kiri"

        # Cache-control for static assets
        if path.startswith("/assets/"):
            response.headers["Cache-Control"] = "public, max-age=86400, stale-while-revalidate=3600"
        elif path in ("/", "/obfuscate", "/faq", "/tos", "/privacy", "/api/docs", "/status"):
            response.headers["Cache-Control"] = "no-cache, must-revalidate"
        elif path in ("/api/stats", "/api/status"):
            response.headers["Cache-Control"] = "public, max-age=30, stale-while-revalidate=10"

        return response

app.add_middleware(_SecurityMiddleware)

# Restrict CORS to same origin for the private obfuscation endpoint;
# public endpoints (stats, health) are fine with open CORS.
_ALLOWED_ORIGINS = os.environ.get("CORS_ORIGINS", "*").split(",")
app.add_middleware(
    CORSMiddleware,
    allow_origins=_ALLOWED_ORIGINS,
    allow_methods=["GET", "POST", "DELETE", "OPTIONS"],
    allow_headers=["X-API-Key", "Content-Type", "Accept", "X-Requested-With"],
    expose_headers=["X-Request-ID"],
    max_age=600,
)

# ── Error page helper ──────────────────────────────────────────────────────────

def _wants_html(request: Request) -> bool:
    accept = request.headers.get("accept", "")
    return "text/html" in accept and "application/json" not in accept

def _error_html_response(code: int, message: str = "") -> HTMLResponse:
    import urllib.parse as _up
    qs = f"?code={code}"
    if message:
        qs += "&message=" + _up.quote(message, safe="")
    error_path = os.path.join(_WEBSITE_DIR, "error.html")
    try:
        with open(error_path, "r", encoding="utf-8") as _f:
            html = _f.read()
        return HTMLResponse(content=html, status_code=code,
                            headers={"X-Error-Code": str(code)})
    except OSError:
        return HTMLResponse(
            content=f"<h1>{code}</h1><p>{message or 'Error'}</p>",
            status_code=code,
        )

@app.exception_handler(404)
async def not_found_handler(request: Request, exc):
    if _wants_html(request):
        return _error_html_response(404)
    return JSONResponse(status_code=404, content={"detail": "Not found."})

@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    if _wants_html(request):
        return _error_html_response(exc.status_code, exc.detail or "")
    return JSONResponse(
        status_code=exc.status_code,
        content={"detail": exc.detail},
        headers=getattr(exc, "headers", None) or {},
    )

# ── Shared state (populated by bot.py via init()) ──────────────────────────────
_user_data:     dict = {}
_whitelist:     dict = {}
_blacklist:     dict = {}
_api_tokens:    dict = {}   # token -> {uid, created_at}
_db_exec_fn     = None      # callable(sql, params)
_obfuscate_fn   = None      # callable(in_path, out_path, level) -> (bool, str)
_darklua_fn     = None      # callable(in_path, out_path, mode) -> (bool, str)
_get_maintenance = None     # callable() -> bool
_get_stats       = None     # callable() -> (int, int)  — (obfuscated, failed)
_inc_stats       = None     # callable(ok: bool) -> None
_session_create_fn = None   # callable(uid, username, avatar) -> session_id
_session_get_fn    = None   # callable(session_id) -> dict|None
_session_delete_fn = None   # callable(session_id) -> None
_get_bot_latency_fn = None  # callable() -> float ms
_get_incidents_fn   = None  # callable() -> list[dict]
_keys_db:       dict = {}
_preset_list_fn     = None
_preset_get_fn      = None
_preset_count_fn    = None
_preset_save_fn     = None
_preset_delete_fn   = None
_preset_limit_fn    = None
_delete_user_data_fn = None
_OWNER_ID: int  = 0

BASE_DAILY_LIMIT = 3
COOLDOWN_SECS    = 300
MAX_INPUT_BYTES  = 2 * 1024 * 1024  # 2 MB — premium
FREE_MAX_BYTES   = 100 * 1024        # 100 KB — free
OBFUSCATE_TIMEOUT = 90


_is_verified_fn = None   # callable(uid) -> bool

def init(
    user_data, whitelist, blacklist, api_tokens,
    db_exec, obfuscate_file_fn, darklua_fn,
    owner_id: int, get_maintenance, get_stats=None, inc_stats=None,
    session_create=None, session_get=None, session_delete=None,
    is_verified=None, get_bot_latency=None, get_incidents=None,
    keys_db=None, preset_list=None, preset_get=None, preset_count=None,
    preset_save=None, preset_delete=None, preset_limit=None,
    delete_user_data=None,
) -> None:
    """Called once by bot.py after all globals are ready."""
    global _user_data, _whitelist, _blacklist, _api_tokens
    global _db_exec_fn, _obfuscate_fn, _darklua_fn, _get_maintenance, _get_stats, _inc_stats, _OWNER_ID
    global _session_create_fn, _session_get_fn, _session_delete_fn, _is_verified_fn
    global _get_bot_latency_fn, _get_incidents_fn
    global _keys_db, _preset_list_fn, _preset_get_fn, _preset_count_fn
    global _preset_save_fn, _preset_delete_fn, _preset_limit_fn, _delete_user_data_fn
    _user_data      = user_data
    _whitelist      = whitelist
    _blacklist      = blacklist
    _api_tokens     = api_tokens
    _db_exec_fn     = db_exec
    _obfuscate_fn   = obfuscate_file_fn
    _darklua_fn     = darklua_fn
    _get_maintenance = get_maintenance
    _get_stats      = get_stats
    _inc_stats      = inc_stats
    _session_create_fn  = session_create
    _session_get_fn     = session_get
    _session_delete_fn  = session_delete
    _OWNER_ID           = owner_id
    _is_verified_fn     = is_verified
    _get_bot_latency_fn = get_bot_latency
    _get_incidents_fn   = get_incidents
    if keys_db is not None:
        _keys_db = keys_db
    _preset_list_fn     = preset_list
    _preset_get_fn      = preset_get
    _preset_count_fn    = preset_count
    _preset_save_fn     = preset_save
    _preset_delete_fn   = preset_delete
    _preset_limit_fn    = preset_limit
    _delete_user_data_fn = delete_user_data


# ── Helpers ────────────────────────────────────────────────────────────────────
def _today() -> str:
    from datetime import datetime, timezone
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


def _is_premium(uid: int) -> bool:
    return uid == _OWNER_ID or uid in _whitelist or \
        time.time() < _user_data.get(uid, {}).get("premium_until", 0.0)


def _daily_count(uid: int) -> int:
    ud = _user_data.get(uid, {})
    return ud.get("count", 0) if ud.get("date") == _today() else 0


def _effective_limit(uid: int) -> int:
    return 10**9 if uid == _OWNER_ID else BASE_DAILY_LIMIT + _user_data.get(uid, {}).get("bonus", 0)


def _on_cooldown(uid: int) -> float:
    return max(0.0, _user_data.get(uid, {}).get("cooldown_until", 0.0) - time.time())


def _get_session_uid(request: Request):
    """Check session cookie. Returns (uid, session_id) or (None, None)."""
    sid = request.cookies.get("nmk_sid")
    if not sid or not _session_get_fn:
        return None, None
    data = _session_get_fn(sid)
    if not data:
        return None, None
    uid = data["uid"]
    if uid in _blacklist:
        return None, None
    return uid, sid


def _require_auth(x_api_key: Optional[str], request: Request = None) -> int:
    ip = _client_ip(request)
    # Session cookie (website Discord login)
    if request:
        uid, _ = _get_session_uid(request)
        if uid is not None:
            return uid
    # API key (REST API / bot builders)
    if not x_api_key:
        _record_bad_auth(ip)
        raise HTTPException(status_code=401, detail="Not logged in. Use Discord login on the website or provide an X-API-Key header.")
    entry = _api_tokens.get(x_api_key)
    if entry is None:
        _record_bad_auth(ip)
        raise HTTPException(status_code=401, detail="Invalid API key.")
    uid = int(entry["uid"])
    if uid in _blacklist:
        raise HTTPException(status_code=403, detail="This account is blacklisted.")
    return uid


def _record_usage(uid: int, premium: bool) -> None:
    if uid not in _user_data:
        _user_data[uid] = {
            "uid": uid, "count": 0, "date": _today(),
            "cooldown_until": 0.0, "bonus": 0,
            "premium_until": 0.0, "gift_cooldown_until": 0.0,
        }
    ud = _user_data[uid]
    if ud.get("date") != _today():
        ud["count"] = 0
        ud["date"]  = _today()
    ud["count"] = ud.get("count", 0) + 1
    if not premium:
        ud["cooldown_until"] = time.time() + COOLDOWN_SECS
    _db_exec_fn(
        "INSERT INTO user_data(uid, count, date, cooldown_until, bonus, premium_until, gift_cooldown_until) "
        "VALUES(?,?,?,?,?,?,?) ON CONFLICT(uid) DO UPDATE SET "
        "count=excluded.count, date=excluded.date, cooldown_until=excluded.cooldown_until, "
        "bonus=excluded.bonus, premium_until=excluded.premium_until, "
        "gift_cooldown_until=excluded.gift_cooldown_until",
        (uid, ud["count"], ud["date"], ud["cooldown_until"],
         ud.get("bonus", 0), ud.get("premium_until", 0.0), ud.get("gift_cooldown_until", 0.0)),
    )


# ── Private endpoint paths ──────────────────────────────────────────────────────
_PRIVATE_PATH       = os.environ.get("API_PRIVATE_PATH", "/api/_/obf")
_PRIVATE_BATCH_PATH = _PRIVATE_PATH + "_batch"

# ── Routes ─────────────────────────────────────────────────────────────────────

@app.get("/api/health", include_in_schema=False)
async def page_health():
    """Health status UI page."""
    return _page("health.html")


@app.get("/api/stats", tags=["Stats"])
async def public_stats():
    """Return the total obfuscation counts (no auth required)."""
    obfuscated, failed = _get_stats() if _get_stats else (0, 0)
    return {
        "obfuscated": obfuscated,
        "failed":     failed,
        "total":      obfuscated + failed,
    }


@app.get("/api/health/status", tags=["Health"])
async def health_status():
    """JSON health check — returns 200 OK when the service is running."""
    return {
        "status": "ok",
        "service": "Kiri API",
        "version": "2.0.0",
        "maintenance": bool(_get_maintenance and _get_maintenance()),
    }


@app.get("/api/status", tags=["Status"])
async def public_status():
    """
    Public status — overall health, per-service indicators, and incident feed.
    No authentication required.
    """
    maintenance = bool(_get_maintenance and _get_maintenance())

    bot_latency = _get_bot_latency_fn() if _get_bot_latency_fn else None
    bot_online  = bot_latency is not None

    incidents: list = _get_incidents_fn() if _get_incidents_fn else []
    active = [i for i in incidents if i.get("status") != "resolved"]

    if maintenance:
        overall = "maintenance"
    elif any(i.get("severity") == "critical" for i in active):
        overall = "outage"
    elif active:
        overall = "degraded"
    else:
        overall = "operational"

    svc_status = "maintenance" if maintenance else "operational"
    bot_status = "maintenance" if maintenance else ("operational" if bot_online else "unknown")

    return {
        "overall":     overall,
        "maintenance": maintenance,
        "services": {
            "website": {"name": "Website",      "status": svc_status, "latency_ms": None},
            "api":     {"name": "API",           "status": svc_status, "latency_ms": None},
            "bot":     {"name": "Discord Bot",   "status": bot_status, "latency_ms": bot_latency},
        },
        "incidents":   incidents,
        "checked_at":  time.time(),
    }


# ── Website pages ───────────────────────────────────────────────────────────────
_WEBSITE_DIR = os.path.join(os.path.dirname(__file__), "website")


def _page(name: str) -> FileResponse:
    path = os.path.join(_WEBSITE_DIR, name)
    if not os.path.isfile(path):
        from fastapi import HTTPException as _H
        raise _H(status_code=404, detail="Page not found.")
    return FileResponse(path, media_type="text/html")


@app.get("/", include_in_schema=False)
async def page_home():
    return _page("index.html")


@app.get("/favicon.ico", include_in_schema=False)
async def favicon():
    ico = os.path.join(_WEBSITE_DIR, "favicon.ico")
    if os.path.isfile(ico):
        return FileResponse(ico)
    from fastapi.responses import Response
    return Response(status_code=204)


@app.get("/obfuscate", include_in_schema=False)
async def page_obfuscate():
    """Serve the obfuscator page with the private endpoint injected as a meta tag."""
    path = os.path.join(_WEBSITE_DIR, "obfuscate.html")
    with open(path, "r", encoding="utf-8") as f:
        html = f.read()
    injection = (
        f'<meta name="x-ep" content="{_PRIVATE_PATH}" />\n'
        f'  <meta name="x-batch-ep" content="{_PRIVATE_BATCH_PATH}" />'
    )
    html = html.replace("</head>", f"  {injection}\n</head>", 1)
    return HTMLResponse(content=html, media_type="text/html")


@app.get("/faq", include_in_schema=False)
async def page_faq():
    return _page("faq.html")


@app.get("/tos", include_in_schema=False)
async def page_tos():
    return _page("tos.html")


@app.get("/privacy", include_in_schema=False)
async def page_privacy():
    return _page("privacy.html")


@app.get("/changelog", include_in_schema=False)
async def page_changelog():
    return _page("changelog.html")


@app.get("/api/docs", include_in_schema=False)
async def page_docs():
    return _page("docs.html")


@app.get("/account", include_in_schema=False)
async def page_account():
    return _page("account.html")


@app.get("/error", include_in_schema=False)
async def page_error():
    return _page("error.html")


@app.get("/status", include_in_schema=False)
async def page_status():
    """Public status page."""
    return _page("status.html")


_VALID_LEVELS      = {1, 3}
_VALID_DL_MODES    = {"minify", "rename", "clean", "shrink", "full"}


# ── Discord OAuth routes ─────────────────────────────────────────────────────────

@app.get("/auth/login", include_in_schema=False)
async def auth_login():
    """Redirect the user to Discord for OAuth authentication."""
    if not _OAUTH_CONFIGURED:
        raise HTTPException(
            status_code=503,
            detail="Discord OAuth is not configured. Set DISCORD_CLIENT_ID, DISCORD_CLIENT_SECRET, and DISCORD_REDIRECT_URI.",
        )
    import secrets as _sec
    state = _sec.token_hex(16)
    params = urllib.parse.urlencode({
        "client_id":     _DISCORD_CLIENT_ID,
        "redirect_uri":  _DISCORD_REDIRECT_URI,
        "response_type": "code",
        "scope":         "identify",
        "state":         state,
        "prompt":        "none",
    })
    resp = RedirectResponse(url=f"https://discord.com/api/oauth2/authorize?{params}")
    resp.set_cookie("nmk_oauth_state", state, max_age=300, httponly=True, samesite="lax", secure=True, path="/")
    return resp


@app.get("/auth/callback", include_in_schema=False)
async def auth_callback(
    request: Request,
    code:    Optional[str] = None,
    state:   Optional[str] = None,
    error:   Optional[str] = None,
):
    """Handle the OAuth callback from Discord."""
    if error:
        return RedirectResponse(url="/obfuscate?auth_error=" + urllib.parse.quote(error or "access_denied"))

    if not _OAUTH_CONFIGURED:
        raise HTTPException(status_code=503, detail="Discord OAuth not configured.")

    stored_state = request.cookies.get("nmk_oauth_state")
    if not stored_state or stored_state != state:
        return RedirectResponse(url="/obfuscate?auth_error=invalid_state")

    if not code:
        return RedirectResponse(url="/obfuscate?auth_error=missing_code")

    # Run blocking Discord API calls in a thread
    def _exchange_and_fetch():
        import requests as _req
        token_resp = _req.post(
            "https://discord.com/api/oauth2/token",
            data={
                "client_id":     _DISCORD_CLIENT_ID,
                "client_secret": _DISCORD_CLIENT_SECRET,
                "grant_type":    "authorization_code",
                "code":          code,
                "redirect_uri":  _DISCORD_REDIRECT_URI,
            },
            timeout=10,
        )
        if not token_resp.ok:
            return None, "token_exchange_failed"
        token_data = token_resp.json()
        access_token = token_data.get("access_token")
        if not access_token:
            return None, "no_access_token"

        user_resp = _req.get(
            "https://discord.com/api/users/@me",
            headers={"Authorization": f"Bearer {access_token}"},
            timeout=10,
        )
        if not user_resp.ok:
            return None, "user_fetch_failed"
        return user_resp.json(), None

    try:
        loop = asyncio.get_event_loop()
        user_data, err = await loop.run_in_executor(None, _exchange_and_fetch)
    except Exception:
        return RedirectResponse(url="/obfuscate?auth_error=internal")

    if err or not user_data:
        return RedirectResponse(url="/obfuscate?auth_error=" + (err or "internal"))

    uid      = int(user_data["id"])
    username = user_data.get("global_name") or user_data.get("username", "")
    avatar   = user_data.get("avatar") or ""

    if uid in _blacklist:
        return RedirectResponse(url="/obfuscate?auth_error=blacklisted")

    if not _session_create_fn:
        return RedirectResponse(url="/obfuscate?auth_error=internal")

    session_id = _session_create_fn(uid, username, avatar)

    resp = RedirectResponse(url="/obfuscate")
    resp.delete_cookie("nmk_oauth_state", path="/")
    resp.set_cookie(
        "nmk_sid", session_id,
        max_age=7 * 24 * 3600, httponly=True, samesite="lax", secure=True, path="/",
    )
    return resp


@app.get("/auth/logout", include_in_schema=False)
async def auth_logout(request: Request):
    """Clear the session cookie and redirect to the obfuscator page."""
    sid = request.cookies.get("nmk_sid")
    if sid and _session_delete_fn:
        _session_delete_fn(sid)
    resp = RedirectResponse(url="/obfuscate")
    resp.delete_cookie("nmk_sid", path="/")
    return resp


_VALID_WEB_LAYERS = {"rename", "deadcode", "flatten", "fracture", "junk", "opaque", "shuffle"}

@app.post(_PRIVATE_PATH, include_in_schema=False)
async def api_obfuscate(
    request:         Request,
    file:            Optional[UploadFile] = File(default=None),
    code:            Optional[str]        = Form(default=None),
    level:           int                  = Form(default=1),
    darklua_mode:    Optional[str]        = Form(default=None),
    disabled_layers: Optional[str]        = Form(default=None),
    x_api_key:       Optional[str]        = Header(default=None),
):
    """
    Obfuscate a Lua script.

    Supply either **file** (`.lua`/`.txt` upload) or **code** (raw Lua text).

    **Headers:** `X-API-Key: nmk_...`
    """
    uid = _require_auth(x_api_key, request)

    # Mirror the Discord bot's verification gate: only verified accounts may
    # obfuscate through the web API.  The owner is always exempt.
    if _is_verified_fn and uid != _OWNER_ID and not _is_verified_fn(uid):
        raise HTTPException(
            status_code=403,
            detail="Account not verified. Run /verify in the Discord server to activate your account.",
        )

    if _get_maintenance and _get_maintenance():
        raise HTTPException(status_code=503, detail="The obfuscator is under maintenance. Try again later.")

    premium = _is_premium(uid)

    if not premium:
        used  = _daily_count(uid)
        limit = _effective_limit(uid)
        if used >= limit:
            raise HTTPException(status_code=429, detail=f"Daily limit reached ({limit} obfuscations). Resets at midnight UTC.")
        cd = _on_cooldown(uid)
        if cd > 0:
            raise HTTPException(status_code=429, detail=f"Cooldown active. Try again in {int(cd)}s.")

    if level not in _VALID_LEVELS:
        raise HTTPException(status_code=400, detail=f"Invalid level. Use 1 (Basic) or 3 (Ultra — premium only).")
    if level == 3 and not premium:
        raise HTTPException(status_code=403, detail="Level 3 (Ultra) is a premium feature.")
    if darklua_mode and darklua_mode not in _VALID_DL_MODES:
        raise HTTPException(status_code=400, detail=f"Invalid darklua_mode. Choose from: {', '.join(sorted(_VALID_DL_MODES))}.")

    # Validate disabled_layers (comma-separated layer names)
    _disabled_layers_str = ""
    if disabled_layers:
        _parts = [p.strip().lower() for p in disabled_layers.split(",") if p.strip()]
        _bad   = [p for p in _parts if p not in _VALID_WEB_LAYERS]
        if _bad:
            raise HTTPException(
                status_code=400,
                detail=f"Unknown layer(s): {', '.join(_bad)}. Valid: {', '.join(sorted(_VALID_WEB_LAYERS))}."
            )
        _disabled_layers_str = ",".join(_parts)

    # Read input bytes
    _size_limit = MAX_INPUT_BYTES if premium else FREE_MAX_BYTES
    _size_label = "2 MB" if premium else "100 KB (2 MB for Premium)"
    if file is not None:
        ext = (file.filename or "").rsplit(".", 1)[-1].lower()
        if ext not in ("lua", "txt"):
            raise HTTPException(status_code=400, detail="Only .lua or .txt files are accepted.")
        raw = await file.read(_size_limit + 1)
        fname = file.filename or "script.lua"
    elif code:
        raw   = code.encode("utf-8")
        fname = "code_block.lua"
    else:
        raise HTTPException(status_code=400, detail="Provide either a file upload or a code field.")

    if len(raw) > _size_limit:
        raise HTTPException(status_code=413, detail=f"Input too large. Maximum is {_size_label}.")

    import asyncio as _asyncio
    loop = _asyncio.get_event_loop()

    def _run_sync():
        with tempfile.TemporaryDirectory() as tmp:
            in_path  = os.path.join(tmp, "input.lua")
            dl_path  = os.path.join(tmp, "darklua.lua")
            out_path = os.path.join(tmp, "output.lua")

            with open(in_path, "wb") as f:
                f.write(raw)

            obf_src = in_path

            # Optional darklua pre-processing (premium only)
            if darklua_mode and _darklua_fn:
                if not premium:
                    raise HTTPException(status_code=403, detail="darklua pre-processing is a premium feature.")
                ok, info = _darklua_fn(in_path, dl_path, darklua_mode)
                if not ok:
                    raise HTTPException(status_code=422, detail=f"darklua failed: {info}")
                obf_src = dl_path

            if not _obfuscate_fn:
                raise HTTPException(status_code=503, detail="Obfuscator not available.")

            ok, info = _obfuscate_fn(obf_src, out_path, level, _disabled_layers_str)

            if not ok:
                if _inc_stats:
                    _inc_stats(False)
                raise HTTPException(status_code=422, detail=f"Obfuscation failed: {info}")

            try:
                with open(out_path, "r", encoding="utf-8", errors="replace") as f:
                    output = f.read()
                size = os.path.getsize(out_path)
            except OSError as e:
                if _inc_stats:
                    _inc_stats(False)
                raise HTTPException(status_code=500, detail=f"Could not read output: {e}")

            if _inc_stats:
                _inc_stats(True)
            _record_usage(uid, premium)

            safe_fname = re.sub(r"[^A-Za-z0-9_.\-]", "_", fname)
            return {"filename": f"obfuscated-{safe_fname}", "output": output, "size": size}

    try:
        result = await loop.run_in_executor(None, _run_sync)
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Internal error: {e}")

    return result


# ── Batch obfuscation endpoint ─────────────────────────────────────────────────
_BATCH_MAX_ZIP_B  = 8 * 1024 * 1024   # 8 MB zip limit
_BATCH_MAX_FILES  = 20                 # max lua/txt files per zip

@app.post(_PRIVATE_BATCH_PATH, include_in_schema=False)
async def api_batch(
    request:         Request,
    file:            UploadFile        = File(...),
    level:           int               = Form(default=1),
    disabled_layers: Optional[str]     = Form(default=None),
    x_api_key:       Optional[str]     = Header(default=None),
):
    """Batch-obfuscate all .lua/.txt files in a .zip (premium only)."""
    uid = _require_auth(x_api_key, request)

    if _is_verified_fn and uid != _OWNER_ID and not _is_verified_fn(uid):
        raise HTTPException(status_code=403,
            detail="Account not verified. Run /verify in the Discord server.")

    if _get_maintenance and _get_maintenance():
        raise HTTPException(status_code=503, detail="The obfuscator is under maintenance.")

    premium = _is_premium(uid)
    if not premium and uid != _OWNER_ID:
        raise HTTPException(status_code=403,
            detail="Batch obfuscation is a Premium feature. Upgrade to use it.")

    if level not in _VALID_LEVELS:
        raise HTTPException(status_code=400, detail="Invalid level. Use 1 or 3.")
    if level == 3 and not premium:
        raise HTTPException(status_code=403, detail="Level 3 (Ultra) is a premium feature.")

    # Validate layer overrides
    _disabled_layers_str = ""
    if disabled_layers:
        _parts = [p.strip().lower() for p in disabled_layers.split(",") if p.strip()]
        _bad   = [p for p in _parts if p not in _VALID_WEB_LAYERS]
        if _bad:
            raise HTTPException(status_code=400,
                detail=f"Unknown layer(s): {', '.join(_bad)}. Valid: {', '.join(sorted(_VALID_WEB_LAYERS))}.")
        _disabled_layers_str = ",".join(_parts)

    if not (file.filename or "").lower().endswith(".zip"):
        raise HTTPException(status_code=400, detail="Upload a .zip file.")

    raw_zip = await file.read(_BATCH_MAX_ZIP_B + 1)
    if len(raw_zip) > _BATCH_MAX_ZIP_B:
        raise HTTPException(status_code=413,
            detail=f"Zip too large. Maximum is {_BATCH_MAX_ZIP_B // (1024*1024)} MB.")

    try:
        zf = zipfile.ZipFile(io.BytesIO(raw_zip))
    except zipfile.BadZipFile:
        raise HTTPException(status_code=400, detail="Invalid zip archive — could not open file.")

    entries = [
        n for n in zf.namelist()
        if not n.endswith("/") and n.lower().endswith((".lua", ".txt"))
    ]
    if not entries:
        raise HTTPException(status_code=400,
            detail="No .lua or .txt files found in the zip.")
    if len(entries) > _BATCH_MAX_FILES:
        raise HTTPException(status_code=400,
            detail=f"Too many files ({len(entries)}). Maximum is {_BATCH_MAX_FILES} per batch.")

    if not _obfuscate_fn:
        raise HTTPException(status_code=503, detail="Obfuscator not available.")

    def _run_batch():
        ok_names: list[str]              = []
        ok_data:  list[bytes]            = []
        failures: list[dict]             = []

        for entry in entries:
            short = os.path.basename(entry) or entry
            try:
                src = zf.read(entry)
            except Exception as exc:
                failures.append({"name": short, "reason": f"Read error: {exc}"})
                continue

            if len(src) > MAX_INPUT_BYTES:
                failures.append({"name": short,
                    "reason": f"File too large ({len(src)//1024} KB, max 2 MB)"})
                continue

            with tempfile.TemporaryDirectory() as tmp:
                in_path  = os.path.join(tmp, "input.lua")
                out_path = os.path.join(tmp, "output.lua")
                with open(in_path, "wb") as fh:
                    fh.write(src)

                ok, info = _obfuscate_fn(in_path, out_path, level, _disabled_layers_str)

                if ok:
                    try:
                        with open(out_path, "rb") as fh:
                            ok_data.append(fh.read())
                        ok_names.append(short)
                    except OSError as exc:
                        failures.append({"name": short, "reason": f"Output read error: {exc}"})
                else:
                    reason = re.sub(r"^Obfuscation failed:\s*", "", info)
                    # Trim to first non-blank line for readability
                    for ln in reason.splitlines():
                        ln = ln.strip()
                        if ln:
                            reason = ln[:300]
                            break
                    failures.append({"name": short, "reason": reason})

        if not ok_names:
            raise HTTPException(status_code=422,
                detail="All files failed to obfuscate. Check that the scripts are valid Lua.")

        # Pack results
        out_buf = io.BytesIO()
        with zipfile.ZipFile(out_buf, "w", zipfile.ZIP_DEFLATED) as out_zip:
            for name, data in zip(ok_names, ok_data):
                out_zip.writestr(f"obf_{name}", data)

        if _inc_stats:
            _inc_stats(True)
        _record_usage(uid, premium)

        return {
            "ok":          len(ok_names),
            "failed_count": len(failures),
            "total":       len(entries),
            "failures":    failures,
            "filename":    "kiri-batch.zip",
            "zip":         base64.b64encode(out_buf.getvalue()).decode(),
        }

    loop = asyncio.get_event_loop()
    try:
        result = await loop.run_in_executor(None, _run_batch)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Internal error: {exc}")

    return result


# ── Public API catch-all ────────────────────────────────────────────────────────
# Any path under /api/_/ that doesn't match the registered private endpoint
# returns a clean 404. When per-user public API tokens ship, valid token routes
# will be registered before this wildcard and will take priority automatically.
@app.api_route(
    "/api/_/{rest:path}",
    methods=["GET", "POST", "PUT", "DELETE", "PATCH", "HEAD", "OPTIONS"],
    include_in_schema=False,
)
async def api_user_catchall(request: Request, rest: str):
    """Catch-all for unknown /api/_/... paths — styled 404 for browsers, JSON for API clients."""
    if _wants_html(request):
        return _error_html_response(404, "This API endpoint does not exist or belongs to a different user.")
    return JSONResponse(
        {
            "error": "not_found",
            "message": "This API endpoint does not exist or belongs to a different user.",
            "status": 404,
            "docs": "/api/docs",
        },
        status_code=404,
    )


@app.get("/api/me", tags=["Account"])
async def get_me(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """
    Return account info for the current session or API key.

    Website users are authenticated via session cookie (set after Discord login).
    REST API users may supply an `X-API-Key` header instead.
    """
    # Try session cookie first
    session_info = None
    sid = request.cookies.get("nmk_sid")
    if sid and _session_get_fn:
        session_info = _session_get_fn(sid)

    if session_info and session_info["uid"] not in _blacklist:
        uid = session_info["uid"]
    else:
        uid = _require_auth(x_api_key, request)

    premium = _is_premium(uid)
    used    = _daily_count(uid)
    limit   = _effective_limit(uid)
    cd      = _on_cooldown(uid)

    premium_until_raw = float(_user_data.get(uid, {}).get("premium_until", 0.0) or 0.0)
    result = {
        "uid":                uid,
        "premium":            premium,
        "premium_until":      premium_until_raw if premium_until_raw > time.time() else None,
        "daily_used":         used,
        "daily_limit":        None if limit >= 10**8 else limit,
        "cooldown_remaining": round(cd, 1),
        "auth_method":        "discord" if session_info else "api_key",
    }

    if session_info:
        avatar = session_info.get("avatar", "")
        result["username"]   = session_info.get("username", "")
        result["avatar_url"] = (
            f"https://cdn.discordapp.com/avatars/{uid}/{avatar}.png?size=64"
            if avatar else
            f"https://cdn.discordapp.com/embed/avatars/{uid % 5}.png"
        )

    result["verified"] = bool(_is_verified_fn and _is_verified_fn(uid))

    return result


# ── Presets & Key Redemption ────────────────────────────────────────────────────

def _format_preset(row: dict) -> dict:
    raw_layers = str(row.get("layers") or "")
    disabled = [p.strip().lower() for p in raw_layers.split(",") if p.strip()]
    return {
        "name":            str(row.get("name", "")),
        "level":           "ultra" if row.get("level") == "ultra" else "basic",
        "expiration":      bool(row.get("expiration", 1)),
        "preserve_name":   bool(row.get("preserve_name", 0)),
        "disabled_layers": disabled,
        "layers":          ",".join(disabled),
        "created_at":      str(row.get("created_at") or ""),
    }


def _normalize_disabled_layers(raw_value) -> str:
    if raw_value is None:
        return ""
    if isinstance(raw_value, list):
        parts = [str(p).strip().lower() for p in raw_value if str(p).strip()]
    elif isinstance(raw_value, str):
        parts = [p.strip().lower() for p in raw_value.split(",") if p.strip()]
    else:
        raise HTTPException(status_code=400, detail="Invalid disabled_layers format.")
    bad = [p for p in parts if p not in _VALID_WEB_LAYERS]
    if bad:
        raise HTTPException(
            status_code=400,
            detail=f"Unknown layer(s): {', '.join(bad)}. Valid: {', '.join(sorted(_VALID_WEB_LAYERS))}.",
        )
    deduped = []
    for p in parts:
        if p not in deduped:
            deduped.append(p)
    return ",".join(deduped)


@app.get("/api/presets", tags=["Presets"])
async def list_presets(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """List saved obfuscation presets for the authenticated account."""
    uid = _require_auth(x_api_key, request)
    if not _preset_list_fn or not _preset_limit_fn:
        raise HTTPException(status_code=503, detail="Presets service is unavailable.")
    rows = [_format_preset(r) for r in _preset_list_fn(uid)]
    return {
        "presets": rows,
        "count":   len(rows),
        "limit":   _preset_limit_fn(uid),
        "premium": _is_premium(uid),
    }


@app.post("/api/presets", tags=["Presets"])
async def save_preset(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """Create or update an obfuscation preset for the authenticated account."""
    uid = _require_auth(x_api_key, request)
    if not (_preset_save_fn and _preset_get_fn and _preset_count_fn and _preset_list_fn and _preset_limit_fn):
        raise HTTPException(status_code=503, detail="Presets service is unavailable.")

    try:
        payload = await request.json()
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")
    if not isinstance(payload, dict):
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")

    name = str(payload.get("name") or "").strip()[:32]
    if not name:
        raise HTTPException(status_code=400, detail="Preset name cannot be empty.")

    raw_level = str(payload.get("level", "basic")).strip().lower()
    if raw_level in ("3", "ultra"):
        level_str = "ultra"
    elif raw_level in ("1", "basic"):
        level_str = "basic"
    else:
        raise HTTPException(status_code=400, detail="Invalid level. Use basic (1) or ultra (3).")

    premium = _is_premium(uid)
    if level_str == "ultra" and not premium:
        raise HTTPException(status_code=403, detail="Level 3 (Ultra) is a premium feature.")

    raw_layers = payload.get("disabled_layers")
    if raw_layers is None:
        raw_layers = payload.get("layers")
    layers_str = _normalize_disabled_layers(raw_layers)

    existing = _preset_get_fn(uid, name)
    limit = _preset_limit_fn(uid)
    if not existing:
        count = _preset_count_fn(uid)
        if count >= limit:
            hint = "" if premium else " Upgrade to Premium for up to 10 presets."
            raise HTTPException(status_code=403, detail=f"Preset limit reached ({count}/{limit}).{hint}")

    expiration = bool(payload["expiration"]) if "expiration" in payload else (bool(existing["expiration"]) if existing else True)
    if "preserve_name" in payload:
        preserve_name = bool(payload["preserve_name"])
        if preserve_name and not premium:
            raise HTTPException(status_code=403, detail="Preserve filename is a premium feature.")
    else:
        preserve_name = bool(existing["preserve_name"]) if existing else False

    _preset_save_fn(uid, name, level_str, expiration, preserve_name, layers_str)
    rows = [_format_preset(r) for r in _preset_list_fn(uid)]
    saved = next((r for r in rows if r["name"].lower() == name.lower()), None)
    return {
        "ok":      True,
        "updated": bool(existing),
        "preset":  saved,
        "presets": rows,
        "count":   len(rows),
        "limit":   limit,
        "premium": premium,
    }


@app.post("/api/presets/delete", tags=["Presets"])
async def delete_preset(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """Delete a saved preset by name for the authenticated account."""
    uid = _require_auth(x_api_key, request)
    if not (_preset_delete_fn and _preset_list_fn and _preset_limit_fn):
        raise HTTPException(status_code=503, detail="Presets service is unavailable.")

    try:
        payload = await request.json()
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")
    if not isinstance(payload, dict):
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")

    name = str(payload.get("name") or "").strip()
    if not name:
        raise HTTPException(status_code=400, detail="Preset name is required.")

    if not _preset_delete_fn(uid, name):
        raise HTTPException(status_code=404, detail=f"No preset named '{name}'.")

    rows = [_format_preset(r) for r in _preset_list_fn(uid)]
    return {
        "ok":      True,
        "deleted": name,
        "presets": rows,
        "count":   len(rows),
        "limit":   _preset_limit_fn(uid),
        "premium": _is_premium(uid),
    }


@app.post("/api/redeem", tags=["Account"])
async def redeem_key(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """Redeem a premium license key for the authenticated account."""
    uid = _require_auth(x_api_key, request)

    try:
        payload = await request.json()
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")
    if not isinstance(payload, dict):
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")

    key = str(payload.get("key") or "").upper().strip()
    if not key:
        raise HTTPException(status_code=400, detail="Please enter a premium key.")

    rec = _keys_db.get(key)
    if not rec:
        raise HTTPException(status_code=404, detail="That key does not exist.")
    if rec.get("expires") and time.time() > rec["expires"]:
        raise HTTPException(status_code=400, detail="That key has expired.")

    max_uses  = int(rec.get("max_uses", 1) or 1)
    use_count = int(rec.get("use_count", 0) or 0)

    if max_uses == 1 and rec.get("redeemed_by") and int(rec["redeemed_by"]) == uid:
        raise HTTPException(status_code=400, detail="You have already redeemed this key.")
    if max_uses == 1 and rec.get("redeemed_by"):
        raise HTTPException(status_code=400, detail="That key has already been used.")
    if max_uses > 1 and use_count >= max_uses:
        raise HTTPException(status_code=400, detail=f"This key has reached its maximum uses ({max_uses}).")

    duration_days = int(rec.get("duration_days", 30) or 30)
    premium_until = time.time() + duration_days * 86400

    if uid not in _user_data:
        _user_data[uid] = {
            "uid": uid,
            "count": 0,
            "date": _today(),
            "cooldown_until": 0.0,
            "bonus": 0,
            "premium_until": 0.0,
            "gift_cooldown_until": 0.0,
            "verified": 1 if (_is_verified_fn and _is_verified_fn(uid)) else 0,
        }
    ud = _user_data[uid]
    ud["premium_until"]  = premium_until
    ud["cooldown_until"] = 0.0

    if _db_exec_fn:
        _db_exec_fn(
            "INSERT INTO user_data(uid, count, date, cooldown_until, bonus, premium_until, gift_cooldown_until, verified) "
            "VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(uid) DO UPDATE SET "
            "premium_until=excluded.premium_until, cooldown_until=excluded.cooldown_until",
            (
                uid,
                int(ud.get("count", 0)),
                ud.get("date", _today()),
                0.0,
                int(ud.get("bonus", 0)),
                float(premium_until),
                float(ud.get("gift_cooldown_until", 0.0)),
                int(ud.get("verified", 1 if (_is_verified_fn and _is_verified_fn(uid)) else 0)),
            ),
        )

    rec["use_count"] = use_count + 1
    if max_uses == 1:
        rec["redeemed_by"] = uid

    if _db_exec_fn:
        _db_exec_fn(
            "UPDATE keys SET use_count=?, redeemed_by=? WHERE key=?",
            (rec["use_count"], rec.get("redeemed_by"), key),
        )

    return {
        "ok":            True,
        "duration_days": duration_days,
        "premium_until": premium_until,
        "message":       f"Premium activated for {duration_days} day{'s' if duration_days != 1 else ''}!",
    }


def _require_csrf_for_cookie_mutation(request: Request, x_api_key: Optional[str]) -> None:
    """Verify Origin/Host or X-Requested-With on cookie-authenticated destructive mutations."""
    if x_api_key:
        return
    if request.headers.get("x-requested-with"):
        return
    origin = request.headers.get("origin", "").strip()
    if origin:
        origin_host = urllib.parse.urlparse(origin).netloc.lower()
        fwd_host = request.headers.get("x-forwarded-host", "").split(",")[0].strip().lower()
        host = request.headers.get("host", "").lower()
        if origin_host and origin_host in {h for h in (fwd_host, host) if h}:
            return
    raise HTTPException(status_code=403, detail="Cross-origin request rejected.")


async def _handle_delete_own_account(request: Request, x_api_key: Optional[str]):
    uid = _require_auth(x_api_key, request)
    _require_csrf_for_cookie_mutation(request, x_api_key)
    if not _delete_user_data_fn:
        raise HTTPException(status_code=503, detail="Account deletion is unavailable.")
    deleted = _delete_user_data_fn(uid, clear_moderation_lists=False)
    resp = JSONResponse({
        "ok": True,
        "uid": uid,
        "deleted": deleted,
        "message": "Your stored account data has been permanently deleted.",
    })
    resp.delete_cookie("nmk_sid", path="/")
    return resp


@app.delete("/api/me", tags=["Account"])
async def delete_me(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """Permanently delete all stored account data for the authenticated user."""
    return await _handle_delete_own_account(request, x_api_key)


@app.post("/api/account/delete", tags=["Account"])
async def delete_account_post(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """Permanently delete all stored account data for the authenticated user."""
    return await _handle_delete_own_account(request, x_api_key)


@app.post("/api/admin/delete-user", tags=["Admin"])
async def admin_delete_user(request: Request, x_api_key: Optional[str] = Header(default=None)):
    """Owner-only endpoint to delete all stored records for a specific Discord user ID."""
    caller_uid = _require_auth(x_api_key, request)
    _require_csrf_for_cookie_mutation(request, x_api_key)
    if caller_uid != _OWNER_ID:
        raise HTTPException(status_code=403, detail="Owner only.")
    if not _delete_user_data_fn:
        raise HTTPException(status_code=503, detail="User deletion is unavailable.")

    try:
        payload = await request.json()
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")
    if not isinstance(payload, dict):
        raise HTTPException(status_code=400, detail="Invalid JSON request body.")

    raw_uid = str(payload.get("uid") or payload.get("user_id") or "").strip()
    if not raw_uid.isdigit():
        raise HTTPException(status_code=400, detail="Provide a valid numeric user ID.")
    target_uid = int(raw_uid)
    if target_uid <= 0:
        raise HTTPException(status_code=400, detail="Provide a valid positive numeric user ID.")
    if target_uid == _OWNER_ID:
        raise HTTPException(status_code=400, detail="Cannot delete the service owner account.")

    deleted = _delete_user_data_fn(target_uid, clear_moderation_lists=True)
    return {
        "ok": True,
        "uid": target_uid,
        "deleted": deleted,
        "message": f"All stored records for user {target_uid} have been deleted.",
    }




# ── Static assets (CSS / JS) — must be mounted AFTER all route definitions ─────
_assets_dir = os.path.join(_WEBSITE_DIR, "assets")
if os.path.isdir(_assets_dir):
    app.mount("/assets", StaticFiles(directory=_assets_dir), name="assets")
