
local M = {}

local function rand_ident(len)
    local chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"
    local t = { "__k" }
    for _ = 1, len do
        local idx = math.random(1, #chars)
        t[#t + 1] = chars:sub(idx, idx)
    end
    return table.concat(t)
end

function M.emit_gate1(L, N, GP)
    local DS      = N.DS
    local obf_num = N.obf_num
    local mangle  = N.mangle

    local NAME_G       = N.NAME_G
    local NAME_PCALL   = N.NAME_PCALL
    local NAME_ERROR   = N.NAME_ERROR
    local NAME_TOSTR   = N.NAME_TOSTR
    local NAME_RAND    = N.NAME_RAND
    local NAME_TYPE    = N.NAME_TYPE
    local NAME_GENV    = N.NAME_GENV
    local NAME_DUMP    = N.NAME_DUMP
    local NAME_CHR2    = N.NAME_CHR2
    local NAME_GINFO   = N.NAME_GINFO
    local NAME_DINFO   = N.NAME_DINFO
    local NAME_GRMT    = N.NAME_GRMT
    local NAME_SETMT   = N.NAME_SETMT
    local NAME_RAWGET  = N.NAME_RAWGET
    local NAME_GETMT   = N.NAME_GETMT
    local NAME_GETFNV  = N.NAME_GETFNV
    local SENTINEL     = N.SENTINEL_PFX_EXPR

    local GMN_OK     = N.GMN_OK
    local GMN_INFO   = N.GMN_INFO
    local GMN_CV     = N.GMN_CV
    local GMN_C1     = N.GMN_C1
    local GMN_ID     = N.GMN_ID
    local GMN_ES     = N.GMN_ES
    local GMN_EM     = N.GMN_EM
    local GMN_C2     = N.GMN_C2
    local GMN_LN     = N.GMN_LN
    local GMN_CL     = N.GMN_CL
    local GMN_LD     = N.GMN_LD
    local GMN_N_VAR  = N.GMN_N
    local GMN_PROBE  = N.GMN_PROBE
    local GMN_DOK    = N.GMN_DOK
    local GMN_WC     = N.GMN_WC
    local GMN_C16    = N.GMN_C16
    local GMN_PMT    = N.GMN_PMT
    local GMN_TOBJ   = N.GMN_TOBJ

    L("    local " .. NAME_G .. " = " .. obf_num(0))
    L("    do")

    local _larg     = NAME_CHR2 .. "(" .. obf_num(108) .. ")"
    local _lua_what = NAME_CHR2 .. "(" .. obf_num(76) .. ").."
                   .. NAME_CHR2 .. "(" .. obf_num(117) .. ").."
                   .. NAME_CHR2 .. "(" .. obf_num(97) .. ")"

    -- C1: pcall is a C/Lua closure
    L("        local " .. GMN_OK .. ", " .. GMN_INFO .. " = " .. NAME_PCALL
        .. "(" .. NAME_GINFO .. ", " .. NAME_PCALL .. ")")
    L("        local " .. GMN_CV .. " = " .. NAME_CHR2 .. "(" .. obf_num(67) .. ")")
    L("        local " .. GMN_C1 .. " = (not " .. NAME_GINFO .. ") or (" .. GMN_OK
        .. " and " .. GMN_INFO .. " and (" .. GMN_INFO .. "[" .. DS("what") .. "] == " .. GMN_CV
        .. " or " .. GMN_INFO .. "[" .. DS("what") .. "] == " .. _lua_what .. "))")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C1 .. " and " .. obf_num(GP[1]) .. " or " .. obf_num(0) .. ")")

    -- C2: error round-trip
    L("        local " .. GMN_ID .. " = " .. SENTINEL .. " .. " .. NAME_TOSTR
        .. "(" .. NAME_RAND .. "(1,1000000000)) .. " .. NAME_TOSTR
        .. "(" .. NAME_RAND .. "(1,1000000000))")
    L("        local " .. GMN_ES .. ", " .. GMN_EM .. " = " .. NAME_PCALL
        .. "(" .. NAME_ERROR .. ", " .. GMN_ID .. ", 0)")
    L("        local " .. GMN_C2 .. " = (not " .. GMN_ES .. ") and "
        .. NAME_TOSTR .. "(" .. GMN_EM .. "):find(" .. GMN_ID .. ", 1, true) ~= nil")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C2 .. " and " .. obf_num(GP[2]) .. " or " .. obf_num(0) .. ")")

    -- C3: relative-line anti-beautifier
    local _larg_sl = NAME_CHR2 .. "(" .. obf_num(83) .. ").." .. NAME_CHR2 .. "(" .. obf_num(108) .. ")"
    L("        local " .. GMN_LN .. " = " .. obf_num(0))
    L("        if " .. NAME_GINFO .. " then")
    L("            local " .. GMN_OK .. ", " .. GMN_INFO .. " = " .. NAME_PCALL
        .. "(" .. NAME_GINFO .. ", 2, " .. _larg_sl .. ")")
    L("            local " .. GMN_CL .. " = " .. GMN_OK .. " and " .. GMN_INFO
        .. " and " .. GMN_INFO .. "[" .. DS("currentline") .. "]")
    L("            local " .. GMN_LD .. " = " .. GMN_OK .. " and " .. GMN_INFO
        .. " and " .. GMN_INFO .. "[" .. DS("linedefined") .. "]")
    L("            if " .. GMN_CL .. " then")
    L("                if " .. GMN_LD .. " then " .. GMN_LN .. " = " .. GMN_CL .. " - " .. GMN_LD
        .. " else " .. GMN_LN .. " = 0 end")
    L("            end")
    L("        end")
    L("        if " .. NAME_DINFO .. " and (not " .. NAME_GINFO .. ") then")
    L("            local " .. GMN_OK .. ", " .. GMN_N_VAR .. " = " .. NAME_PCALL
        .. "(" .. NAME_DINFO .. ", 2, " .. _larg .. ")")
    L("            if " .. GMN_OK .. " and " .. NAME_TYPE .. "(" .. GMN_N_VAR
        .. ") == " .. DS("number") .. " then " .. GMN_LN .. " = " .. GMN_N_VAR .. " end")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + ((" .. GMN_LN .. " <= " .. obf_num(20) .. ") and " .. obf_num(GP[3]) .. " or " .. obf_num(0) .. ")")

    -- C4 + C5..C13: string.dump succeeds on Lua fn, fails on C stdlib fns
    L("        if " .. NAME_DUMP .. " then")
    L("            local " .. GMN_PROBE .. " = function() return 1 end")
    L("            local " .. GMN_DOK .. " = " .. NAME_PCALL
        .. "(" .. NAME_DUMP .. ", " .. GMN_PROBE .. ")")
    L("            if " .. GMN_DOK .. " then")
    L("                if " .. NAME_GINFO .. " then")
    L("                    local " .. GMN_OK .. ", " .. GMN_INFO .. " = " .. NAME_PCALL
        .. "(" .. NAME_GINFO .. ", " .. NAME_DUMP .. ")")
    L("                    local " .. GMN_WC .. " = (not " .. GMN_OK
        .. ") or (" .. GMN_INFO .. " and (" .. GMN_INFO .. "[" .. DS("what") .. "] == " .. GMN_CV
        .. " or " .. GMN_INFO .. "[" .. DS("what") .. "] == " .. _lua_what .. "))")
    L("                    " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_WC .. " and " .. obf_num(0) .. " or " .. obf_num(GP[5]) .. ")")
    L("                end")

    local _ds_labels = {
        N.NAME_BYTE, N.NAME_SUB, N.NAME_CHR2, N.NAME_TCAT,
        N.NAME_TUNP, N.NAME_TOSTR, N.NAME_TYPE, N.NAME_PCALL, N.NAME_ERROR,
    }
    local _gpi = 5
    for _, lf in ipairs(_ds_labels) do
        _gpi = _gpi + 1
        local p = obf_num(GP[_gpi])
        L("                do local _ds=" .. NAME_PCALL .. "(" .. NAME_DUMP .. "," .. lf
            .. ") " .. NAME_G .. "=" .. NAME_G .. "+(_ds and " .. p .. " or 0) end")
    end

    L("            end")
    L("        end")

    -- C16: type() override detection
    L("        local " .. GMN_C16 .. " = true")
    L("        do")
    L("            local " .. GMN_PMT .. " = {}")
    L("            " .. GMN_PMT .. "[" .. DS("__type") .. "] = " .. DS("number"))
    L("            local " .. GMN_OK .. "," .. GMN_TOBJ .. " = " .. NAME_PCALL
        .. "(" .. NAME_SETMT .. ",{}," .. GMN_PMT .. ")")
    L("            if " .. GMN_OK .. " then " .. GMN_C16 .. " = (" .. NAME_TYPE
        .. "(" .. GMN_TOBJ .. ") == " .. DS("table") .. ") end")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C16 .. " and " .. obf_num(GP[21]) .. " or " .. obf_num(0) .. ")")

    -- C_HONEYPOT: Catch-all __index proxy env-logger detection (nonexistent random globals)
    do
        local _hp1 = rand_ident(14)
        local _hp2 = rand_ident(14)
        local _hp_ok = mangle()
        local _hp_v1 = mangle()
        local _hp_v2 = mangle()
        L("        local " .. _hp_ok .. " = true")
        L("        if " .. NAME_GENV .. " then")
        L("            local " .. _hp_v1 .. " = " .. NAME_GENV .. "[" .. DS(_hp1) .. "]")
        L("            local " .. _hp_v2 .. " = " .. NAME_GENV .. "[" .. DS(_hp2) .. "]")
        L("            if " .. _hp_v1 .. " ~= nil or " .. _hp_v2 .. " ~= nil then " .. _hp_ok .. " = false end")
        L("        end")
        L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. _hp_ok .. " and " .. obf_num(GP[26]) .. " or " .. obf_num(0) .. ")")
    end

    -- C_LOGGER_TRAP: Catch known env-logger globals & logging tables
    do
        local _lg_ok = mangle()
        L("        local " .. _lg_ok .. " = true")
        L("        if " .. NAME_GENV .. " then")
        L("            for _, k in ipairs({" .. DS("kolenvlogger") .. ", " .. DS("envlogger") .. ", " .. DS("__ENV_LOGS") .. ", " .. DS("logger") .. "}) do")
        L("                if " .. NAME_RAWGET .. "(" .. NAME_GENV .. ", k) ~= nil then " .. _lg_ok .. " = false end")
        L("            end")
        L("        end")
        L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. _lg_ok .. " and " .. obf_num(GP[25]) .. " or " .. obf_num(0) .. ")")
    end

    -- C_ENVMT: Spy metatable check on _ENV, _G, getfenv(0), getfenv(1)
    do
        local _emt_ok  = mangle()
        local _emt_fn  = mangle()
        local _emt_tbl = mangle()
        local _emt_mt  = mangle()
        local _emt_idx = mangle()
        local _emt_mt2 = mangle()
        local _emt_fe0 = mangle()
        local _emt_fe1 = mangle()
        local _emt_okf = mangle()
        local _emt_g   = mangle()
        local _k_idx   = DS("__index")
        local _k_nidx  = DS("__newindex")
        local _k_call  = DS("__call")
        local _k_pairs = DS("__pairs")
        local _t_tbl   = DS("table")
        local _t_fn    = DS("function")

        L("        local " .. _emt_ok .. " = true")
        L("        local function " .. _emt_fn .. "(" .. _emt_tbl .. ")")
        L("            if not " .. _emt_tbl .. " then return true end")
        L("            local " .. _emt_mt .. " = (" .. NAME_GRMT .. " and " .. NAME_GRMT .. "(" .. _emt_tbl .. ")) or ("
            .. NAME_GETMT .. " and " .. NAME_GETMT .. "(" .. _emt_tbl .. "))")
        L("            if not " .. _emt_mt .. " then return true end")
        L("            if " .. NAME_TYPE .. "(" .. _emt_mt .. ") ~= " .. _t_tbl .. " then return false end")
        L("            if " .. NAME_RAWGET .. "(" .. _emt_mt .. "," .. _k_nidx .. ") ~= nil then return false end")
        L("            if " .. NAME_RAWGET .. "(" .. _emt_mt .. "," .. _k_call .. ") ~= nil then return false end")
        L("            if " .. NAME_RAWGET .. "(" .. _emt_mt .. "," .. _k_pairs .. ") ~= nil then return false end")
        L("            local " .. _emt_idx .. " = " .. NAME_RAWGET .. "(" .. _emt_mt .. "," .. _k_idx .. ")")
        L("            if " .. NAME_TYPE .. "(" .. _emt_idx .. ") == " .. _t_fn .. " then return false end")
        L("            if " .. NAME_TYPE .. "(" .. _emt_idx .. ") == " .. _t_tbl .. " then")
        L("                local " .. _emt_mt2 .. " = (" .. NAME_GRMT .. " and " .. NAME_GRMT .. "(" .. _emt_idx .. ")) or ("
            .. NAME_GETMT .. " and " .. NAME_GETMT .. "(" .. _emt_idx .. "))")
        L("                if " .. _emt_mt2 .. " then")
        L("                    if " .. NAME_TYPE .. "(" .. _emt_mt2 .. ") ~= " .. _t_tbl .. " then return false end")
        L("                    if " .. NAME_RAWGET .. "(" .. _emt_mt2 .. "," .. _k_nidx .. ") ~= nil then return false end")
        L("                    if " .. NAME_TYPE .. "(" .. NAME_RAWGET .. "(" .. _emt_mt2 .. "," .. _k_idx .. ")) == " .. _t_fn .. " then return false end")
        L("                end")
        L("            end")
        L("            return true")
        L("        end")
        L("        " .. _emt_ok .. " = " .. _emt_ok .. " and " .. _emt_fn .. "(" .. NAME_GENV .. ")")
        L("        if " .. NAME_GENV .. " then")
        L("            local " .. _emt_g .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("_G") .. ")")
        L("            if " .. _emt_g .. " then " .. _emt_ok .. " = " .. _emt_ok .. " and " .. _emt_fn .. "(" .. _emt_g .. ") end")
        L("        end")
        L("        if " .. NAME_GETFNV .. " then")
        L("            local " .. _emt_okf .. "," .. _emt_fe0 .. " = " .. NAME_PCALL .. "(" .. NAME_GETFNV .. ",0)")
        L("            if " .. _emt_okf .. " then " .. _emt_ok .. " = " .. _emt_ok .. " and " .. _emt_fn .. "(" .. _emt_fe0 .. ") end")
        L("            local " .. _emt_okf .. "," .. _emt_fe1 .. " = " .. NAME_PCALL .. "(" .. NAME_GETFNV .. ",1)")
        L("            if " .. _emt_okf .. " then " .. _emt_ok .. " = " .. _emt_ok .. " and " .. _emt_fn .. "(" .. _emt_fe1 .. ") end")
        L("        end")
        L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. _emt_ok .. " and " .. obf_num(GP[27]) .. " or " .. obf_num(0) .. ")")
    end

    L("    end")
end

function M.emit_gate2(L, N, GP, base_g)
    local DS      = N.DS
    local obf_num = N.obf_num
    local mangle  = N.mangle

    local NAME_G       = N.NAME_G
    local NAME_G2      = N.NAME_G2
    local NAME_PCALL   = N.NAME_PCALL
    local NAME_XPCALL  = N.NAME_XPCALL
    local NAME_ERROR   = N.NAME_ERROR
    local NAME_TOSTR   = N.NAME_TOSTR
    local NAME_TONUM   = N.NAME_TONUM
    local NAME_RAND    = N.NAME_RAND
    local NAME_TYPE    = N.NAME_TYPE
    local NAME_GENV    = N.NAME_GENV
    local NAME_DUMP    = N.NAME_DUMP
    local NAME_BYTE    = N.NAME_BYTE
    local NAME_SUB     = N.NAME_SUB
    local NAME_CHR2    = N.NAME_CHR2
    local NAME_TCAT    = N.NAME_TCAT
    local NAME_TUNP    = N.NAME_TUNP
    local NAME_GINFO   = N.NAME_GINFO
    local NAME_GHOOK   = N.NAME_GHOOK
    local NAME_SETHK   = N.NAME_SETHK
    local NAME_GLOCAL  = N.NAME_GLOCAL
    local NAME_GUPVAL  = N.NAME_GUPVAL
    local NAME_DINFO   = N.NAME_DINFO
    local NAME_GRMT    = N.NAME_GRMT
    local NAME_TYPOF   = N.NAME_TYPOF
    local NAME_SETMT   = N.NAME_SETMT
    local NAME_GETMT   = N.NAME_GETMT
    local NAME_RAWGET  = N.NAME_RAWGET
    local NAME_GETFNV  = N.NAME_GETFNV
    local NAME_SETFNV  = N.NAME_SETFNV
    local NAME_ISCC    = N.NAME_ISCC
    local NAME_ISLC    = N.NAME_ISLC
    local NAME_ISCFN   = N.NAME_ISCFN

    local GMN_OK     = N.GMN_OK
    local GMN_MT     = N.GMN_MT
    local GMN_RSVC   = N.GMN_RSVC
    local GMN_CONN   = N.GMN_CONN
    local GMN_TYP    = N.GMN_TYP
    local GMN_HOK    = N.GMN_HOK
    local GMN_HK     = N.GMN_HK
    local GMN_C19    = N.GMN_C19
    local GMN_C20    = N.GMN_C20
    local GMN_GLOK   = N.GMN_GLOK

    L("    local " .. NAME_G2 .. " = " .. obf_num(0))
    L("    do")

    -- Self-calibrating C-function verifier (catches Lua spy wrappers & spoofed probes)
    local _p_lua   = mangle()
    local _cal_ok  = mangle()
    local _use_isc = mangle()
    local _use_isl = mangle()
    local _use_di  = mangle()
    local _use_gi  = mangle()
    local _use_dmp = mangle()
    local _use_sf  = mangle()
    local _c_fn    = mangle()
    local _t_ok    = mangle()
    local _t_res   = mangle()
    local _t_env   = mangle()
    local _k_fn    = DS("function")
    local _k_c     = DS("[C]")
    local _k_s     = DS("s")
    local _k_S     = DS("S")
    local _k_what  = DS("what")
    local _k_C_ch  = DS("C")
    local _k_Lua   = DS("Lua")

    L("        local " .. _p_lua .. " = function() end")
    L("        local " .. _cal_ok .. " = true")
    L("        local " .. _use_isc .. " = false")
    L("        local " .. _use_isl .. " = false")
    L("        local " .. _use_di  .. " = false")
    L("        local " .. _use_gi  .. " = false")
    L("        local " .. _use_dmp .. " = false")
    L("        local " .. _use_sf  .. " = false")

    L("        if " .. NAME_ISCC .. " ~= nil then")
    L("            if " .. NAME_TYPE .. "(" .. NAME_ISCC .. ") ~= " .. _k_fn .. " then " .. _cal_ok .. " = false")
    L("            else local " .. _t_ok .. "," .. _t_res .. " = " .. NAME_PCALL .. "(" .. NAME_ISCC .. "," .. _p_lua .. ") if not " .. _t_ok .. " or " .. _t_res .. " ~= false then " .. _cal_ok .. " = false else " .. _use_isc .. " = true end end")
    L("        end")

    L("        if " .. NAME_ISLC .. " ~= nil then")
    L("            if " .. NAME_TYPE .. "(" .. NAME_ISLC .. ") ~= " .. _k_fn .. " then " .. _cal_ok .. " = false")
    L("            else local " .. _t_ok .. "," .. _t_res .. " = " .. NAME_PCALL .. "(" .. NAME_ISLC .. "," .. _p_lua .. ") if not " .. _t_ok .. " or " .. _t_res .. " ~= true then " .. _cal_ok .. " = false else " .. _use_isl .. " = true end end")
    L("        end")

    L("        if " .. NAME_DINFO .. " ~= nil then")
    L("            local " .. _t_ok .. "," .. _t_res .. " = " .. NAME_PCALL .. "(" .. NAME_DINFO .. "," .. _p_lua .. "," .. _k_s .. ")")
    L("            if " .. _t_ok .. " then if " .. _t_res .. " == " .. _k_c .. " then " .. _cal_ok .. " = false else " .. _use_di .. " = true end end")
    L("        end")

    L("        if " .. NAME_GINFO .. " ~= nil then")
    L("            local " .. _t_ok .. "," .. _t_res .. " = " .. NAME_PCALL .. "(" .. NAME_GINFO .. "," .. _p_lua .. "," .. _k_S .. ")")
    L("            if " .. _t_ok .. " and " .. _t_res .. " then if " .. _t_res .. "[" .. _k_what .. "] ~= " .. _k_Lua .. " then " .. _cal_ok .. " = false else " .. _use_gi .. " = true end end")
    L("        end")

    L("        if " .. NAME_DUMP .. " ~= nil then")
    L("            if " .. NAME_PCALL .. "(" .. NAME_DUMP .. "," .. _p_lua .. ") then " .. _use_dmp .. " = true else " .. _cal_ok .. " = false end")
    L("        end")

    L("        if " .. NAME_SETFNV .. " ~= nil and " .. NAME_GETFNV .. " ~= nil then")
    L("            local " .. _t_ok .. "," .. _t_env .. " = " .. NAME_PCALL .. "(" .. NAME_GETFNV .. ",1)")
    L("            if " .. _t_ok .. " and " .. _t_env .. " then if " .. NAME_PCALL .. "(" .. NAME_SETFNV .. "," .. _p_lua .. "," .. _t_env .. ") then " .. _use_sf .. " = true end end")
    L("        end")

    L("        local function " .. NAME_ISCFN .. "(" .. _c_fn .. ")")
    L("            if " .. NAME_TYPE .. "(" .. _c_fn .. ") ~= " .. _k_fn .. " then return false end")
    L("            if " .. _use_isc .. " and not " .. NAME_ISCC .. "(" .. _c_fn .. ") then return false end")
    L("            if " .. _use_isl .. " and " .. NAME_ISLC .. "(" .. _c_fn .. ") then return false end")
    L("            if " .. _use_di .. " then local ok,s=" .. NAME_PCALL .. "(" .. NAME_DINFO .. "," .. _c_fn .. "," .. _k_s .. ") if ok and s~=" .. _k_c .. " then return false end end")
    L("            if " .. _use_gi .. " then local ok,t=" .. NAME_PCALL .. "(" .. NAME_GINFO .. "," .. _c_fn .. "," .. _k_S .. ") if ok and t and t[" .. _k_what .. "]~=" .. _k_C_ch .. " then return false end end")
    L("            if " .. _use_dmp .. " and " .. NAME_PCALL .. "(" .. NAME_DUMP .. "," .. _c_fn .. ") then return false end")
    L("            if " .. _use_sf .. " and " .. NAME_PCALL .. "(" .. NAME_SETFNV .. "," .. _c_fn .. ",{}) then return false end")
    L("            return true")
    L("        end")

    -- Verify core stdlib primitives + env-logger target globals
    local _chk_ok = mangle()
    L("        local " .. _chk_ok .. " = " .. _cal_ok)
    local _core_fns = {
        NAME_PCALL, NAME_XPCALL, NAME_ERROR, NAME_TOSTR, NAME_TONUM,
        NAME_TYPE, NAME_RAND, NAME_BYTE, NAME_SUB, NAME_CHR2, NAME_TCAT,
    }
    for _, fn_sym in ipairs(_core_fns) do
        L("        if " .. fn_sym .. " ~= nil and not " .. NAME_ISCFN .. "(" .. fn_sym .. ") then " .. _chk_ok .. " = false end")
    end

    local _env_c_names = {
        "pcall", "xpcall", "error", "rawget", "getmetatable", "setmetatable",
        "tostring", "tonumber", "type", "loadstring", "load", "getfenv",
        "setfenv",
    }
    local _env_v = mangle()
    L("        if " .. NAME_GENV .. " then")
    for _, gn in ipairs(_env_c_names) do
        L("            do local " .. _env_v .. " = " .. NAME_GENV .. "[" .. DS(gn) .. "] if " .. _env_v .. " ~= nil and not " .. NAME_ISCFN .. "(" .. _env_v .. ") then " .. _chk_ok .. " = false end end")
    end
    for _, gn in ipairs({"print", "warn", "writefile", "request", "http_request"}) do
        L("            do local " .. _env_v .. " = " .. NAME_GENV .. "[" .. DS(gn) .. "] if " .. _env_v .. " ~= nil and " .. NAME_TYPE .. "(" .. _env_v .. ") ~= " .. _k_fn .. " then " .. _chk_ok .. " = false end end")
    end
    L("        end")
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. _chk_ok .. " and " .. obf_num(GP[28]) .. " or " .. obf_num(0) .. ")")

    -- Strict Roblox identity checks (catches fake game / Enum / workspace / RunService Lua tables)
    local _rbx_pass = mangle()
    local _gobj     = mangle()
    local _eobj     = mangle()
    local _wobj     = mangle()
    local _is_dm    = mangle()
    local _t_ud     = DS("userdata")
    local _t_inst   = DS("Instance")
    local _t_enums  = DS("Enums")

    L("        local " .. _rbx_pass .. " = true")
    L("        if " .. NAME_GENV .. " then")
    L("            local " .. _gobj .. " = " .. NAME_GENV .. "[" .. DS("game") .. "]")
    L("            if " .. _gobj .. " ~= nil then")
    L("                local " .. _is_dm .. " = false")
    L("                if " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " then " .. _is_dm .. " = true")
    L("                elseif " .. NAME_TYPE .. "(" .. _gobj .. "[" .. DS("IsA") .. "]) == " .. _k_fn .. " then")
    L("                    local ok,res = " .. NAME_PCALL .. "(" .. _gobj .. "[" .. DS("IsA") .. "]," .. _gobj .. "," .. DS("DataModel") .. ")")
    L("                    if ok and res then " .. _is_dm .. " = true end")
    L("                elseif " .. _gobj .. "[" .. DS("GetService") .. "] ~= nil or " .. _gobj .. "[" .. DS("HttpGet") .. "] ~= nil or " .. _gobj .. "[" .. DS("IsLoaded") .. "] ~= nil then")
    L("                    " .. _is_dm .. " = true")
    L("                end")
    L("                if " .. _is_dm .. " then")
    L("                    if " .. NAME_TYPE .. "(" .. _gobj .. ") ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                    if " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " and " .. NAME_TYPOF .. "(" .. _gobj .. ") ~= " .. _t_inst .. " then " .. _rbx_pass .. " = false end")
    L("                    if " .. _gobj .. "[" .. DS("GetService") .. "] ~= nil and " .. NAME_TYPE .. "(" .. _gobj .. "[" .. DS("GetService") .. "]) ~= " .. _k_fn .. " then " .. _rbx_pass .. " = false end")
    L("                    if " .. NAME_GRMT .. " or " .. NAME_GETMT .. " then")
    L("                        local " .. GMN_OK .. "," .. GMN_MT)
    L("                        if " .. NAME_GRMT .. " then " .. GMN_OK .. "," .. GMN_MT .. " = " .. NAME_PCALL .. "(" .. NAME_GRMT .. "," .. _gobj .. ") else " .. GMN_OK .. "," .. GMN_MT .. " = " .. NAME_PCALL .. "(" .. NAME_GETMT .. "," .. _gobj .. ") end")
    L("                        if " .. GMN_OK .. " and " .. GMN_MT .. " ~= nil then")
    L("                            if " .. NAME_TYPE .. "(" .. GMN_MT .. ") == " .. DS("table") .. " then")
    L("                                local _im = " .. NAME_RAWGET .. "(" .. GMN_MT .. "," .. DS("__index") .. ")")
    L("                                local _nm = " .. NAME_RAWGET .. "(" .. GMN_MT .. "," .. DS("__newindex") .. ")")
    L("                                local _cm = " .. NAME_RAWGET .. "(" .. GMN_MT .. "," .. DS("__namecall") .. ")")
    L("                                if _cm == nil and _im == nil and _nm == nil then " .. _rbx_pass .. " = false end")
    L("                                if _im ~= nil and " .. NAME_TYPE .. "(_im) == " .. _k_fn .. " and not " .. NAME_ISCFN .. "(_im) then " .. _rbx_pass .. " = false end")
    L("                                if _cm ~= nil and " .. NAME_TYPE .. "(_cm) == " .. _k_fn .. " and not " .. NAME_ISCFN .. "(_cm) then " .. _rbx_pass .. " = false end")
    L("                            elseif not (" .. NAME_GRMT .. " == nil and " .. NAME_TYPE .. "(" .. GMN_MT .. ") == " .. DS("string") .. ") then")
    L("                                " .. _rbx_pass .. " = false")
    L("                            end")
    L("                        end")
    L("                    end")
    L("                end")
    L("            end")

    L("            local " .. _eobj .. " = " .. NAME_GENV .. "[" .. DS("Enum") .. "]")
    L("            if " .. _eobj .. " ~= nil then")
    L("                if " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " then")
    L("                    if " .. NAME_TYPE .. "(" .. _eobj .. ") ~= " .. _t_ud .. " or " .. NAME_TYPOF .. "(" .. _eobj .. ") ~= " .. _t_enums .. " then " .. _rbx_pass .. " = false end")
    L("                elseif " .. _eobj .. "[" .. DS("SizeConstraint") .. "] ~= nil or " .. _eobj .. "[" .. DS("KeyCode") .. "] ~= nil then")
    L("                    if " .. NAME_TYPE .. "(" .. _eobj .. ") ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                end")
    L("                if " .. _eobj .. "[" .. DS("SizeConstraint") .. "] == nil then " .. _rbx_pass .. " = false end")
    L("            end")

    L("            local " .. _wobj .. " = " .. NAME_GENV .. "[" .. DS("workspace") .. "]")
    L("            if " .. _wobj .. " ~= nil and " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " then")
    L("                if " .. NAME_TYPE .. "(" .. _wobj .. ") ~= " .. _t_ud .. " or " .. NAME_TYPOF .. "(" .. _wobj .. ") ~= " .. _t_inst .. " then " .. _rbx_pass .. " = false end")
    L("            end")

    L("            if " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " and " .. _gobj .. " ~= nil and " .. NAME_TYPE .. "(" .. _gobj .. "[" .. DS("GetService") .. "]) == " .. _k_fn .. " then")
    L("                local " .. GMN_OK .. "," .. GMN_RSVC .. " = " .. NAME_PCALL .. "(" .. _gobj .. "[" .. DS("GetService") .. "]," .. _gobj .. "," .. DS("RunService") .. ")")
    L("                if " .. GMN_OK .. " and " .. GMN_RSVC .. " then")
    L("                    if " .. NAME_TYPE .. "(" .. GMN_RSVC .. ") ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                    local hb = " .. GMN_RSVC .. "[" .. DS("Heartbeat") .. "]")
    L("                    if hb then")
    L("                        if " .. NAME_TYPE .. "(hb) ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                        local c_ok," .. GMN_CONN .. " = " .. NAME_PCALL .. "(hb[" .. DS("Connect") .. "],hb,function()end)")
    L("                        if c_ok and " .. GMN_CONN .. " then")
    L("                            if " .. NAME_TYPE .. "(" .. GMN_CONN .. ") ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                            local t_ok," .. GMN_TYP .. " = " .. NAME_PCALL .. "(" .. NAME_TYPOF .. "," .. GMN_CONN .. ")")
    L("                            if t_ok and " .. GMN_TYP .. " ~= " .. DS("RBXScriptConnection") .. " and " .. GMN_TYP .. " ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                            " .. NAME_PCALL .. "(" .. GMN_CONN .. "[" .. DS("Disconnect") .. "]," .. GMN_CONN .. ")")
    L("                        end")
    L("                    end")
    L("                end")
    L("            end")
    L("        end")
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. _rbx_pass .. " and " .. obf_num(GP[29]) .. " or " .. obf_num(0) .. ")")

    -- C19: debug hook interface sentinel
    L("        local " .. GMN_C19 .. " = true")
    L("        if " .. NAME_SETHK .. " and " .. NAME_GHOOK .. " then")
    L("            local " .. GMN_HOK .. " = function() end")
    L("            " .. NAME_SETHK .. "(" .. GMN_HOK .. "," .. DS("l") .. ",0)")
    L("            local " .. GMN_HK .. " = " .. NAME_GHOOK .. "()")
    L("            " .. NAME_SETHK .. "()")
    L("            " .. GMN_C19 .. " = (" .. GMN_HK .. " == " .. GMN_HOK .. ")")
    L("        end")
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. GMN_C19 .. " and " .. obf_num(GP[30]) .. " or " .. obf_num(0) .. ")")

    -- C20: debug.getlocal / debug.getupvalue not Lua-wrapped
    L("        local " .. GMN_C20 .. " = true")
    L("        if " .. NAME_GLOCAL .. " and not " .. NAME_ISCFN .. "(" .. NAME_GLOCAL .. ") then " .. GMN_C20 .. " = false end")
    L("        if " .. NAME_GUPVAL .. " and not " .. NAME_ISCFN .. "(" .. NAME_GUPVAL .. ") then " .. GMN_C20 .. " = false end")
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. GMN_C20 .. " and " .. obf_num(GP[31]) .. " or " .. obf_num(0) .. ")")

    -- Cross-gate lock: Gate 1 must equal BASE_G
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + ((" .. NAME_G .. " == " .. obf_num(base_g) .. ") and " .. obf_num(GP[32]) .. " or " .. obf_num(0) .. ")")

    L("    end")
end

return M
