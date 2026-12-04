--[[
  Namaiki Obfuscator — Executor Debug Script
  ==========================================
  Paste this DIRECTLY into your executor (do NOT obfuscate it first).
  It replicates every anti-tamper check (C1-C18) and VM compatibility
  probe used by the obfuscator so you can see exactly which one is
  causing the output to silently fail.

  Read the output from top to bottom:
    PASS  = the check will behave correctly inside obfuscated output
    FAIL  = this check is tripping the anti-tamper gate (g accumulates)
    SKIP  = check skipped because a dependency is missing
    INFO  = informational, not pass/fail
--]]

local results = {}
local function report(tag, label, passed, note)
    local icon = passed == nil and "SKIP" or (passed and "PASS" or "FAIL")
    local line = string.format("[%s] %s%s", icon, label, note and (" | " .. tostring(note)) or "")
    results[#results + 1] = line
    print(line)
end

print("\n============================================================")
print(" Namaiki Obfuscator — Executor Compatibility Debug Report")
print("============================================================\n")

-- ─── SECTION 0: Environment fingerprint ────────────────────────────────────

report("ENV", "Lua version (_VERSION)", true, _VERSION)
report("ENV", "_G available", _G ~= nil)
report("ENV", "_ENV available", _ENV ~= nil)
report("ENV", "getfenv() available", getfenv ~= nil)
report("ENV", "setfenv() available", setfenv ~= nil)
report("ENV", "rawget() available", rawget ~= nil)
report("ENV", "bit32 library", bit32 ~= nil)
report("ENV", "bit32.bxor()", bit32 and bit32.bxor ~= nil)
report("ENV", "math.random()", math and math.random ~= nil)
report("ENV", "table.unpack()", table and table.unpack ~= nil)
report("ENV", "unpack() global", unpack ~= nil)
report("ENV", "string.dump()", string and string.dump ~= nil)
report("ENV", "debug library", debug ~= nil)
report("ENV", "debug.getinfo()", debug and debug.getinfo ~= nil)
report("ENV", "debug.info() [Roblox]", debug and debug.info ~= nil)
report("ENV", "debug.sethook()", debug and debug.sethook ~= nil)
report("ENV", "debug.getfenv()", debug and debug.getfenv ~= nil)
report("ENV", "setmetatable()", setmetatable ~= nil)
report("ENV", "getmetatable()", getmetatable ~= nil)
report("ENV", "getrawmetatable() [executor]", getrawmetatable ~= nil)
report("ENV", "typeof() [Roblox]", typeof ~= nil)
report("ENV", "game [Roblox DataModel]", game ~= nil)
report("ENV", "Enum [Roblox]", Enum ~= nil)
report("ENV", "RunService available", game and pcall(function() return game:GetService("RunService") end) and true or false)

print("")

-- ─── SECTION 1: Anti-tamper gate simulation ────────────────────────────────
-- Each Cx mirrors the exact logic from obfuscate.lua.
-- g accumulates a nonzero prime for every failing check.
-- If g ~= 0 at the end, the blob polynomial unmask is wrong → silent fail.

local g = 0
local DUMMY_PRIME = 99991   -- we use a fixed value; the real script uses random primes

local _pcall      = pcall
local _error      = error
local _tostring   = tostring
local _type       = type
local _rawget     = rawget
local _str        = string
local _dbg        = debug
local _tbl        = table
local _genv       = _ENV or (getfenv and getfenv(0)) or _G
local _dump       = _str and _str.dump
local _byte       = _str and _str.byte
local _sub        = _str and _str.sub
local _chr        = _str and _str.char
local _tcat       = _tbl and _tbl.concat
local _tunp       = (_tbl and _tbl.unpack) or unpack
local _ginfo      = _dbg and _dbg.getinfo
local _dinfo      = _dbg and _dbg.info       -- Roblox debug.info
local _grmt       = _genv and _genv.getrawmetatable
local _typeof     = (_genv and _genv.typeof) or _type
local _setmt      = _genv and _genv.setmetatable or setmetatable
local _getmt      = _genv and _genv.getmetatable or getmetatable
local _getfnv     = _genv and _genv.getfenv or getfenv

-- C1: debug.getinfo(pcall).what == 'C' or 'Lua'
do
    if not _ginfo then
        report("C1", "C1 getinfo(pcall).what", nil, "debug.getinfo not available — SKIP")
    else
        local ok, info = _pcall(_ginfo, _pcall)
        local what = ok and info and info.what
        local pass = ok and info and (what == "C" or what == "Lua")
        g = g + (pass and 0 or DUMMY_PRIME)
        report("C1", "C1 getinfo(pcall).what == 'C'|'Lua'", pass, what and ("got: " .. tostring(what)) or "no info")
    end
end

-- C2: error() round-trip preserves the message
do
    local sentinel = "Xx" .. tostring(math.random(1, 1000000000)) .. tostring(math.random(1, 1000000000))
    local es, em = _pcall(_error, sentinel, 0)
    local pass = (not es) and _tostring(em):find(sentinel, 1, true) ~= nil
    g = g + (pass and 0 or DUMMY_PRIME)
    report("C2", "C2 error() round-trip preserves message", pass, not pass and ("got: " .. tostring(em)) or nil)
end

-- C3: currentline - linedefined <= 20 (anti-beautifier line check)
-- NOTE: this check will show FAIL when you run this debug script at the top
-- level because the script itself is large. Inside the actual obfuscated
-- loader the function is compact, so the delta is always < 20. This FAIL
-- here is a known false-positive specific to running the debug helper.
do
    local ln = 0
    if _ginfo then
        local ok, info = _pcall(_ginfo, 2, "Sl")
        local cl = ok and info and info.currentline
        local ld = ok and info and info.linedefined
        if cl then
            ln = ld and (cl - ld) or 0
        end
    elseif _dinfo then
        local ok, n = _pcall(_dinfo, 2, "l")
        if ok and _type(n) == "number" then ln = n end
    end
    local pass = ln <= 20
    -- do NOT add to g here — this is a known false-positive in the debug helper
    report("C3", "C3 anti-beautifier line check (<= 20)", pass,
        "line delta: " .. tostring(ln) .. (pass and "" or " (expected FAIL when running this debug script directly — not a real problem)"))
end

-- C4: string.dump succeeds on a plain Lua closure
do
    if not _dump then
        report("C4", "C4 string.dump on Lua closure", nil, "string.dump not available — SKIP (will not gate)")
    else
        local probe = function() return 1 end
        local dok = _pcall(_dump, probe)
        local pass = dok  -- must succeed
        -- sub-check: dump's own getinfo.what should be 'C'
        local wc_pass = true
        if dok and _ginfo then
            local ok2, info2 = _pcall(_ginfo, _dump)
            wc_pass = (not ok2) or (info2 and (info2.what == "C" or info2.what == "Lua"))
        end
        g = g + (pass and 0 or DUMMY_PRIME)
        g = g + (wc_pass and 0 or DUMMY_PRIME)
        report("C4", "C4 string.dump succeeds on Lua closure", pass)
        report("C4b", "C4b string.dump getinfo.what acceptable", wc_pass)
    end
end

-- C5-C13: string.dump must FAIL on C stdlib functions
-- (if dump succeeds on these, the executor has patched them to Lua — g fires)
do
    if not _dump then
        report("C5", "C5-C13 dump-slot checks", nil, "string.dump not available — SKIP")
    else
        local slots = {
            {"C5",  "string.byte",   _byte},
            {"C6s", "string.sub",    _sub},
            {"C7s", "string.char",   _chr},
            {"C8",  "table.concat",  _tcat},
            {"C9",  "table.unpack",  _tunp},
            {"C10", "tostring",      _tostring},
            {"C11", "type",          _type},
            {"C12s","pcall",         _pcall},
            {"C13s","error",         _error},
        }
        for _, entry in ipairs(slots) do
            local id, name, fn = entry[1], entry[2], entry[3]
            if fn == nil then
                report(id, id .. " dump(" .. name .. ") should fail", nil, "function not available — SKIP")
            else
                local ok_dump = _pcall(_dump, fn)
                -- dump succeeding on a C function is BAD (executor wrapped it)
                local pass = not ok_dump
                g = g + (pass and 0 or DUMMY_PRIME)
                report(id, id .. " dump(" .. name .. ") FAILS (is C)", pass,
                    ok_dump and "WARN: dump succeeded — executor has Lua-wrapped this C fn" or nil)
            end
        end
    end
end

-- C6r: Roblox getrawmetatable(game) — game metatable should have __namecall
do
    local rbxok = false
    if _genv and _genv.game then
        rbxok = _pcall(function() _genv.game:IsA("DataModel") end)
    end
    if not rbxok then
        report("C6r", "C6r Roblox game metatable check", nil, "not on Roblox — SKIP")
    else
        if not _grmt then
            report("C6r", "C6r getrawmetatable(game).__namecall exists", nil, "getrawmetatable not available — SKIP")
        else
            local ok, mt = _pcall(_grmt, game)
            if not ok or mt == nil then
                report("C6r", "C6r getrawmetatable(game).__namecall exists", nil, "pcall failed or mt nil — SKIP")
            else
                local has_namecall = rawget(mt, "__namecall") ~= nil
                local has_index    = rawget(mt, "__index")    ~= nil
                local has_newindex = rawget(mt, "__newindex") ~= nil
                -- gate passes when at least one metamethod exists (real Roblox)
                local pass = has_namecall or has_index or has_newindex
                g = g + (pass and 0 or DUMMY_PRIME)
                report("C6r", "C6r game metatable has metamethods", pass,
                    string.format("__namecall=%s __index=%s __newindex=%s",
                        tostring(has_namecall), tostring(has_index), tostring(has_newindex)))
            end
        end
    end
end

-- C7: _G.pcall == pcall or type is "function"
do
    local gp = _genv and _genv.pcall
    local pass = (gp == nil or gp == _pcall or _type(gp) == "function")
    g = g + (pass and 0 or DUMMY_PRIME)
    report("C7", "C7 _G.pcall == pcall or is function", pass,
        gp ~= _pcall and ("_G.pcall is " .. _type(gp) .. (gp ~= nil and " (different reference!)" or "")) or nil)
end

-- C12: rawget(_ENV, "pcall") acceptable
do
    if not _rawget or not _genv then
        report("C12", "C12 rawget(_ENV,'pcall') check", nil, "rawget or _ENV missing — SKIP")
    else
        local gp2 = _rawget(_genv, "pcall")
        local pass = (gp2 == nil or gp2 == _pcall or _type(gp2) == "function")
        g = g + (pass and 0 or DUMMY_PRIME)
        report("C12", "C12 rawget(_ENV,'pcall') == nil|pcall|fn", pass,
            gp2 ~= nil and gp2 ~= _pcall and ("got different reference, type=" .. _type(gp2)) or nil)
    end
end

-- C13: Enum.SizeConstraint exists (Roblox enum completeness)
do
    if not (_genv and _genv.Enum) then
        report("C13", "C13 Enum.SizeConstraint exists", nil, "Enum not available — SKIP")
    else
        local pass = _genv.Enum.SizeConstraint ~= nil
        g = g + (pass and 0 or DUMMY_PRIME)
        report("C13", "C13 Enum.SizeConstraint ~= nil", pass)
    end
end

-- C14: typeof(RBXScriptConnection) == "RBXScriptConnection" or "userdata"
do
    if _typeof == _type then
        report("C14", "C14 typeof(RBXScriptConnection)", nil, "typeof == type (not Roblox) — SKIP")
    else
        local rsvc_ok, rsvc = _pcall(function() return game:GetService("RunService") end)
        if not rsvc_ok or not rsvc then
            report("C14", "C14 typeof(RBXScriptConnection)", nil, "RunService unavailable — SKIP")
        else
            local hb = rsvc.Heartbeat
            if not hb then
                report("C14", "C14 typeof(RBXScriptConnection)", nil, "Heartbeat nil — SKIP")
            else
                local conn_ok, conn = _pcall(function() return hb:Connect(function() end) end)
                if not conn_ok or not conn then
                    report("C14", "C14 typeof(RBXScriptConnection)", nil, "Connect failed — SKIP")
                else
                    local tok, typ = _pcall(_typeof, conn)
                    local pass = tok and (typ == "RBXScriptConnection" or typ == "userdata")
                    g = g + (pass and 0 or DUMMY_PRIME)
                    report("C14", "C14 typeof(conn) == 'RBXScriptConnection'|'userdata'", pass,
                        "got: " .. tostring(typ))
                    _pcall(function() conn:Disconnect() end)
                end
            end
        end
    end
end

-- C16: type() not overridden — setmetatable({},{__type="number"}) should still return "table"
do
    local pmt = {__type = "number"}
    local ok16, tobj = _pcall(_setmt, {}, pmt)
    if ok16 then
        local got = _type(tobj)
        local pass = (got == "table")
        g = g + (pass and 0 or DUMMY_PRIME)
        report("C16", "C16 type() not overridden by __type metamethod", pass,
            "type() returned: " .. tostring(got))
    else
        report("C16", "C16 type() override check", nil, "setmetatable failed — SKIP")
    end
end

-- C17: string.dump(pcall) must FAIL  (pcall is a C fn)
do
    if not _dump then
        report("C17", "C17 string.dump(pcall) FAILS", nil, "string.dump not available — SKIP")
    else
        local ok17 = _pcall(_dump, _pcall)
        local pass = not ok17
        g = g + (pass and 0 or DUMMY_PRIME)
        report("C17", "C17 string.dump(pcall) FAILS (pcall is C)", pass,
            ok17 and "WARN: dump succeeded on pcall — executor Lua-wrapped pcall" or nil)
    end
end

-- C18: getfenv(1) metatable has no __newindex (spy-env detection)
do
    if not _getfnv then
        report("C18", "C18 getfenv(1) spy-env check", nil, "getfenv not available — SKIP")
    else
        local fenv1 = _getfnv(1)
        if not fenv1 then
            report("C18", "C18 getfenv(1) spy-env check", nil, "getfenv(1) returned nil — SKIP")
        else
            local femt = _getmt(fenv1)
            if not femt then
                report("C18", "C18 getfenv(1) has no __newindex spy", true, "no metatable on fenv")
            else
                local ni = rawget(femt, "__newindex")
                local pass = (ni == nil)
                g = g + (pass and 0 or DUMMY_PRIME)
                report("C18", "C18 getfenv(1).__newindex == nil", pass,
                    ni ~= nil and ("WARN: __newindex is " .. _type(ni) .. " — executor is spying on globals") or nil)
            end
        end
    end
end

-- ─── SECTION 2: g accumulator summary ─────────────────────────────────────

print("\n------------------------------------------------------------")
if g == 0 then
    print("[PASS] g accumulator = 0  →  anti-tamper gate CLEAN")
    print("       Obfuscated scripts should execute correctly.")
else
    print("[FAIL] g accumulator = " .. tostring(g) .. "  →  gate IS TRIPPED")
    print("       Every FAIL above adds a prime to g.")
    print("       The blob polynomial unmask will be WRONG → silent fail.")
    print("       Fix each FAIL above; then obfuscated output will run.")
end
print("------------------------------------------------------------")

-- ─── SECTION 3: VM feature probes ─────────────────────────────────────────

print("\n--- VM compatibility probes ---")

-- table.unpack vs unpack
do
    local u = (table and table.unpack) or unpack
    local ok = u ~= nil
    report("VM", "table.unpack or unpack available", ok)
    if ok then
        local a, b = u({10, 20})
        report("VM", "unpack({10,20}) works", a == 10 and b == 20)
    end
end

-- bit32 XOR
do
    if bit32 and bit32.bxor then
        report("VM", "bit32.bxor(0xFF, 0x0F) == 0xF0", bit32.bxor(0xFF, 0x0F) == 0xF0)
    else
        report("VM", "bit32.bxor — arithmetic fallback will be used", nil, "no bit32")
    end
end

-- pcall returns
do
    local ok, v = pcall(function() return 42 end)
    report("VM", "pcall return value", ok and v == 42)
end

-- closures / upvals
do
    local function make() local x = 7 return function() return x end end
    report("VM", "closures / upvalues work", make()() == 7)
end

-- varargs
do
    local function va(...) local t = {...} return #t end
    report("VM", "varargs (...) work", va(1, 2, 3) == 3)
end

-- setmetatable __index
do
    local t = setmetatable({}, {__index = function(_, k) return k .. "!" end})
    report("VM", "setmetatable __index works", t.hello == "hello!")
end

-- string.byte / string.char round-trip
do
    local s = "Namaiki"
    local b = {string.byte(s, 1, #s)}
    local u = (table and table.unpack) or unpack
    local s2 = string.char(u(b))
    report("VM", "string.byte/char round-trip", s2 == s)
end

-- math operations (used in decrypt)
do
    local v = (3 * 5) % 5      -- 15 % 5 == 0
    report("VM", "arithmetic + modulo", v == 0)
    local v2 = math.floor(17 / 5)
    report("VM", "math.floor()", v2 == 3)
end

-- large table construction (blob size test)
do
    local t = {}
    for i = 1, 2000 do t[i] = i end
    report("VM", "large table (2000 entries)", #t == 2000)
end

-- recursive function (decoder is recursive)
do
    local function fib(n) if n <= 1 then return n end return fib(n-1) + fib(n-2) end
    report("VM", "recursion (fib(10)=55)", fib(10) == 55)
end

-- string concatenation
do
    local parts = {}
    for i = 1, 100 do parts[i] = "x" end
    local s = table.concat(parts)
    report("VM", "table.concat (100 items)", #s == 100)
end

-- ─── Final summary ─────────────────────────────────────────────────────────

print("\n============================================================")
local fails = 0
for _, r in ipairs(results) do
    if r:sub(1,6) == "[FAIL]" then fails = fails + 1 end
end
if fails == 0 then
    print(" All checks passed — environment is fully compatible.")
else
    print(string.format(" %d check(s) FAILED — fix these to make obfuscated output run.", fails))
end
print("============================================================\n")
