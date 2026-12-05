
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
        for _, lg_name in ipairs({"kolenvlogger", "envlogger", "__ENV_LOGS", "logger", "KolEnvLogger"}) do
            L("            if " .. NAME_RAWGET .. "(" .. NAME_GENV .. ", " .. DS(lg_name) .. ") ~= nil then " .. _lg_ok .. " = false end")
        end
        L("        end")
        L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. _lg_ok .. " and " .. obf_num(GP[25]) .. " or " .. obf_num(0) .. ")")
    end

    -- C_ENVMT: Spy metatable check on _ENV, _G, getfenv(0), getfenv(1) + getrawmetatable/getfenv canary identity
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
        local _cmt     = mangle()
        local _cobj    = mangle()
        local _cgot    = mangle()
        local _ce      = mangle()
        local _cf      = mangle()
        local _k_idx   = DS("__index")
        local _k_nidx  = DS("__newindex")
        local _k_call  = DS("__call")
        local _k_pairs = DS("__pairs")
        local _k_mt    = DS("__metatable")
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
        L("        if " .. NAME_GRMT .. " and " .. NAME_SETMT .. " then")
        L("            local " .. _cmt .. " = {[" .. _k_mt .. "]=" .. DS("locked") .. ",[" .. _k_idx .. "]=function()return 1 end}")
        L("            local " .. _emt_okf .. "," .. _cobj .. " = " .. NAME_PCALL .. "(" .. NAME_SETMT .. ",{}," .. _cmt .. ")")
        L("            if " .. _emt_okf .. " and " .. _cobj .. " then")
        L("                local _okg," .. _cgot .. " = " .. NAME_PCALL .. "(" .. NAME_GRMT .. "," .. _cobj .. ")")
        L("                if not _okg or not (" .. (N.NAME_RAWEQ and (N.NAME_RAWEQ .. "(" .. _cgot .. "," .. _cmt .. ")") or (_cgot .. "==" .. _cmt)) .. ") then " .. _emt_ok .. " = false end")
        L("            end")
        L("        end")
        L("        if " .. NAME_GETFNV .. " and " .. N.NAME_SETFNV .. " then")
        L("            local " .. _ce .. " = {}")
        L("            local " .. _cf .. " = function() end")
        L("            if " .. NAME_PCALL .. "(" .. N.NAME_SETFNV .. "," .. _cf .. "," .. _ce .. ") then")
        L("                local _okg," .. _cgot .. " = " .. NAME_PCALL .. "(" .. NAME_GETFNV .. "," .. _cf .. ")")
        L("                if not _okg or not (" .. (N.NAME_RAWEQ and (N.NAME_RAWEQ .. "(" .. _cgot .. "," .. _ce .. ")") or (_cgot .. "==" .. _ce)) .. ") then " .. _emt_ok .. " = false end")
        L("            end")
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
    local NAME_RAWEQ   = N.NAME_RAWEQ
    local NAME_ISHOOK  = N.NAME_ISHOOK
    local NAME_ISEXC   = N.NAME_ISEXC
    local NAME_GRENV   = N.NAME_GRENV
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
    local _k_src   = DS("source")
    local _k_C_ch  = DS("C")
    local _k_Lua   = DS("Lua")
    local _k_str   = DS("string")
    local _k_tbl   = DS("table")
    local _k_ud    = DS("userdata")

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

    -- GP[28]: Verify core stdlib primitives + env-logger target globals
    local _chk_ok = mangle()
    L("        local " .. _chk_ok .. " = " .. _cal_ok)
    local _core_fns = {
        NAME_PCALL, NAME_XPCALL, NAME_ERROR, NAME_TOSTR, NAME_TONUM,
        NAME_TYPE, NAME_RAND, NAME_BYTE, NAME_SUB, NAME_CHR2, NAME_TCAT,
        NAME_RAWEQ,
    }
    for _, fn_sym in ipairs(_core_fns) do
        L("        if " .. fn_sym .. " ~= nil and not " .. NAME_ISCFN .. "(" .. fn_sym .. ") then " .. _chk_ok .. " = false end")
    end

    local _env_c_names = {
        "pcall", "xpcall", "error", "rawget", "rawequal", "getmetatable", "setmetatable",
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

    -- GP[22]: UNC/sUNC isfunctionhooked detection (defeats hookfunction + newcclosure in kolenvlogger v1.8)
    do
        local _hk_pass = mangle()
        local _hk_use  = mangle()
        local _hk_fn   = mangle()
        local _inst_t  = mangle()
        local _v3_t    = mangle()
        local _ud_t    = mangle()
        local _c3_t    = mangle()
        local _rc_t    = mangle()
        local _ti_t    = mangle()
        local _gm_v    = mangle()
        L("        local " .. _hk_pass .. " = true")
        L("        if " .. NAME_ISHOOK .. " ~= nil then")
        L("            if " .. NAME_TYPE .. "(" .. NAME_ISHOOK .. ") ~= " .. _k_fn .. " then " .. _hk_pass .. " = false")
        L("            else")
        L("                local " .. _t_ok .. "," .. _t_res .. " = " .. NAME_PCALL .. "(" .. NAME_ISHOOK .. "," .. _p_lua .. ")")
        L("                local " .. _hk_use .. " = (" .. _t_ok .. " and " .. _t_res .. " == false)")
        L("                if " .. _t_ok .. " and " .. _t_res .. " ~= false then " .. _hk_pass .. " = false end")
        L("                if " .. _hk_use .. " then")
        L("                    local function " .. _hk_fn .. "(f)")
        L("                        if f == nil then return end")
        L("                        local _ho,_hr = " .. NAME_PCALL .. "(" .. NAME_ISHOOK .. ",f)")
        L("                        if _ho and _hr == true then " .. _hk_pass .. " = false end")
        L("                    end")
        L("                    " .. _hk_fn .. "(" .. NAME_ISHOOK .. ")")
        for _, sym in ipairs({NAME_PCALL, NAME_XPCALL, NAME_ERROR, NAME_TOSTR, NAME_TYPE, NAME_RAWEQ, NAME_GETMT, NAME_SETMT, NAME_GRMT, NAME_GETFNV, NAME_SETFNV}) do
            L("                    " .. _hk_fn .. "(" .. sym .. ")")
        end
        L("                    if " .. NAME_GENV .. " then")
        for _, gn in ipairs({"loadstring", "rawget", "rawequal", "typeof", "getrawmetatable", "getfenv", "setfenv"}) do
            L("                        " .. _hk_fn .. "(" .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS(gn) .. "))")
        end
        L("                        local " .. _inst_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Instance") .. ")")
        L("                        if " .. _inst_t .. " then " .. _hk_fn .. "(" .. _inst_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _v3_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Vector3") .. ")")
        L("                        if " .. _v3_t .. " then " .. _hk_fn .. "(" .. _v3_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _ud_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("UDim2") .. ")")
        L("                        if " .. _ud_t .. " then " .. _hk_fn .. "(" .. _ud_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _c3_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Color3") .. ")")
        L("                        if " .. _c3_t .. " then " .. _hk_fn .. "(" .. _c3_t .. "[" .. DS("fromRGB") .. "]) end")
        L("                        local " .. _rc_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Rect") .. ")")
        L("                        if " .. _rc_t .. " then " .. _hk_fn .. "(" .. _rc_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _ti_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("TweenInfo") .. ")")
        L("                        if " .. _ti_t .. " then " .. _hk_fn .. "(" .. _ti_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _gm_v .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("game") .. ")")
        L("                        if " .. _gm_v .. " ~= nil then " .. _hk_fn .. "(" .. _gm_v .. "[" .. DS("GetService") .. "]) end")
        L("                    end")
        L("                end")
        L("            end")
        L("        end")
        L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. _hk_pass .. " and " .. obf_num(GP[22]) .. " or " .. obf_num(0) .. ")")
    end

    -- GP[23]: Self-calibrated UNC/sUNC isexecutorclosure / checkclosure on pure engine/Roblox builtins
    do
        local _ex_pass = mangle()
        local _ex_use  = mangle()
        local _ex_fn   = mangle()
        local _m_t     = mangle()
        local _abs_f   = mangle()
        local _s_t     = mangle()
        local _t_t     = mangle()
        local _inst_t  = mangle()
        local _v3_t    = mangle()
        local _ud_t    = mangle()
        local _c3_t    = mangle()
        local _rc_t    = mangle()
        local _ti_t    = mangle()
        local _gm_v    = mangle()
        L("        local " .. _ex_pass .. " = true")
        L("        if " .. NAME_ISEXC .. " ~= nil and " .. NAME_GENV .. " then")
        L("            if " .. NAME_TYPE .. "(" .. NAME_ISEXC .. ") ~= " .. _k_fn .. " then " .. _ex_pass .. " = false")
        L("            else")
        L("                local " .. _m_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("math") .. ")")
        L("                local " .. _abs_f .. " = " .. _m_t .. " and " .. NAME_RAWGET .. "(" .. _m_t .. "," .. DS("abs") .. ")")
        L("                local _ok1,_r1 = " .. NAME_PCALL .. "(" .. NAME_ISEXC .. "," .. _p_lua .. ")")
        L("                local _ok2,_r2 = _abs_f and " .. NAME_PCALL .. "(" .. NAME_ISEXC .. "," .. _abs_f .. ") or false,nil")
        L("                local " .. _ex_use .. " = (_ok1 and _r1 == true and _ok2 and _r2 == false)")
        L("                if " .. _ex_use .. " then")
        L("                    local function " .. _ex_fn .. "(f)")
        L("                        if " .. NAME_TYPE .. "(f) ~= " .. _k_fn .. " then return end")
        L("                        local _eo,_er = " .. NAME_PCALL .. "(" .. NAME_ISEXC .. ",f)")
        L("                        if _eo and _er == true then " .. _ex_pass .. " = false end")
        L("                    end")
        for _, gn in ipairs({"pcall","xpcall","error","rawget","rawequal","getmetatable","setmetatable","tostring","tonumber","type","select","next"}) do
            L("                    " .. _ex_fn .. "(" .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS(gn) .. "))")
        end
        L("                    if " .. _m_t .. " then")
        for _, mn in ipairs({"floor","abs","random"}) do
            L("                        " .. _ex_fn .. "(" .. NAME_RAWGET .. "(" .. _m_t .. "," .. DS(mn) .. "))")
        end
        L("                    end")
        L("                    local " .. _s_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("string") .. ")")
        L("                    if " .. _s_t .. " then")
        for _, sn in ipairs({"byte","sub","char"}) do
            L("                        " .. _ex_fn .. "(" .. NAME_RAWGET .. "(" .. _s_t .. "," .. DS(sn) .. "))")
        end
        L("                    end")
        L("                    local " .. _t_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("table") .. ")")
        L("                    if " .. _t_t .. " then " .. _ex_fn .. "(" .. NAME_RAWGET .. "(" .. _t_t .. "," .. DS("concat") .. ")) end")
        L("                    if " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " then")
        L("                        " .. _ex_fn .. "(" .. NAME_TYPOF .. ")")
        L("                        local " .. _inst_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Instance") .. ")")
        L("                        if " .. _inst_t .. " then " .. _ex_fn .. "(" .. _inst_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _v3_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Vector3") .. ")")
        L("                        if " .. _v3_t .. " then " .. _ex_fn .. "(" .. _v3_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _ud_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("UDim2") .. ")")
        L("                        if " .. _ud_t .. " then " .. _ex_fn .. "(" .. _ud_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _c3_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Color3") .. ")")
        L("                        if " .. _c3_t .. " then " .. _ex_fn .. "(" .. _c3_t .. "[" .. DS("fromRGB") .. "]) end")
        L("                        local " .. _rc_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Rect") .. ")")
        L("                        if " .. _rc_t .. " then " .. _ex_fn .. "(" .. _rc_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _ti_t .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("TweenInfo") .. ")")
        L("                        if " .. _ti_t .. " then " .. _ex_fn .. "(" .. _ti_t .. "[" .. DS("new") .. "]) end")
        L("                        local " .. _gm_v .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("game") .. ")")
        L("                        if " .. _gm_v .. " ~= nil then " .. _ex_fn .. "(" .. _gm_v .. "[" .. DS("GetService") .. "]) end")
        L("                    end")
        L("                end")
        L("            end")
        L("        end")
        L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. _ex_pass .. " and " .. obf_num(GP[23]) .. " or " .. obf_num(0) .. ")")
    end

    -- GP[24]: getrenv() rawequal identity check (catches replaced globals/tables in _ENV vs clean Roblox env)
    do
        local _gr_pass = mangle()
        local _renv    = mangle()
        local _cmp_eq  = mangle()
        local _gv      = mangle()
        local _rv      = mangle()
        L("        local " .. _gr_pass .. " = true")
        L("        if " .. NAME_GRENV .. " ~= nil and " .. NAME_GENV .. " then")
        L("            if " .. NAME_TYPE .. "(" .. NAME_GRENV .. ") ~= " .. _k_fn .. " then " .. _gr_pass .. " = false")
        L("            else")
        L("                local " .. _t_ok .. "," .. _renv .. " = " .. NAME_PCALL .. "(" .. NAME_GRENV .. ")")
        L("                if " .. _t_ok .. " and " .. NAME_TYPE .. "(" .. _renv .. ") == " .. _k_tbl .. " then")
        L("                    local function " .. _cmp_eq .. "(a,b)")
        L("                        if a == nil or b == nil then return true end")
        L("                        if " .. NAME_RAWEQ .. " then return " .. NAME_RAWEQ .. "(a,b) end")
        L("                        return a == b")
        L("                    end")
        for _, kn in ipairs({
            "game", "workspace", "Enum", "Instance", "Vector3", "UDim2", "Color3", "Rect", "TweenInfo",
            "typeof", "rawget", "rawequal",
        }) do
            L("                    if not " .. _cmp_eq .. "(" .. NAME_GENV .. "[" .. DS(kn) .. "]," .. NAME_RAWGET .. "(" .. _renv .. "," .. DS(kn) .. ")) then " .. _gr_pass .. " = false end")
        end
        for _, pair in ipairs({
            {"Instance", "new"}, {"Vector3", "new"}, {"UDim2", "new"},
            {"Color3", "fromRGB"}, {"Rect", "new"}, {"TweenInfo", "new"},
            {"math", "floor"}, {"math", "abs"}, {"math", "random"},
            {"string", "byte"}, {"string", "sub"}, {"string", "char"},
            {"table", "concat"},
        }) do
            local tname, fname = pair[1], pair[2]
            L("                    do local " .. _gv .. "=" .. NAME_GENV .. "[" .. DS(tname) .. "] local " .. _rv .. "=" .. NAME_RAWGET .. "(" .. _renv .. "," .. DS(tname) .. ") if " .. NAME_TYPE .. "(" .. _gv .. ")==" .. _k_tbl .. " and " .. NAME_TYPE .. "(" .. _rv .. ")==" .. _k_tbl .. " then if not " .. _cmp_eq .. "(" .. NAME_RAWGET .. "(" .. _gv .. "," .. DS(fname) .. ")," .. NAME_RAWGET .. "(" .. _rv .. "," .. DS(fname) .. ")) then " .. _gr_pass .. " = false end end end")
        end
        L("                end")
        L("            end")
        L("        end")
        L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. _gr_pass .. " and " .. obf_num(GP[24]) .. " or " .. obf_num(0) .. ")")
    end

    -- GP[29]: Strict Roblox identity checks + Instance.new("Folder") circular-parent & shared-metatable trap
    local _rbx_pass = mangle()
    local _gobj     = mangle()
    local _eobj     = mangle()
    local _wobj     = mangle()
    local _iobj     = mangle()
    local _inew     = mangle()
    local _fld      = mangle()
    local _is_dm    = mangle()
    local _t_ud     = _k_ud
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
    L("                            if " .. NAME_TYPE .. "(" .. GMN_MT .. ") == " .. _k_tbl .. " then")
    L("                                local _im = " .. NAME_RAWGET .. "(" .. GMN_MT .. "," .. DS("__index") .. ")")
    L("                                local _nm = " .. NAME_RAWGET .. "(" .. GMN_MT .. "," .. DS("__newindex") .. ")")
    L("                                local _cm = " .. NAME_RAWGET .. "(" .. GMN_MT .. "," .. DS("__namecall") .. ")")
    L("                                if _cm == nil and _im == nil and _nm == nil then " .. _rbx_pass .. " = false end")
    L("                                if _im ~= nil and " .. NAME_TYPE .. "(_im) == " .. _k_fn .. " and not " .. NAME_ISCFN .. "(_im) then " .. _rbx_pass .. " = false end")
    L("                                if _cm ~= nil and " .. NAME_TYPE .. "(_cm) == " .. _k_fn .. " and not " .. NAME_ISCFN .. "(_cm) then " .. _rbx_pass .. " = false end")
    L("                            elseif not (" .. NAME_GRMT .. " == nil and " .. NAME_TYPE .. "(" .. GMN_MT .. ") == " .. _k_str .. ") then")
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
    L("                    local _hb = " .. GMN_RSVC .. "[" .. DS("Heartbeat") .. "]")
    L("                    if _hb then")
    L("                        if " .. NAME_TYPE .. "(_hb) ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                        local _cok," .. GMN_CONN .. " = " .. NAME_PCALL .. "(_hb[" .. DS("Connect") .. "],_hb,function()end)")
    L("                        if _cok and " .. GMN_CONN .. " then")
    L("                            if " .. NAME_TYPE .. "(" .. GMN_CONN .. ") ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                            local _tok," .. GMN_TYP .. " = " .. NAME_PCALL .. "(" .. NAME_TYPOF .. "," .. GMN_CONN .. ")")
    L("                            if _tok and " .. GMN_TYP .. " ~= " .. DS("RBXScriptConnection") .. " and " .. GMN_TYP .. " ~= " .. _t_ud .. " then " .. _rbx_pass .. " = false end")
    L("                            " .. NAME_PCALL .. "(" .. GMN_CONN .. "[" .. DS("Disconnect") .. "]," .. GMN_CONN .. ")")
    L("                        end")
    L("                    end")
    L("                end")
    L("            end")

    -- Instance.new("Folder") circular-parent & shared C++ metatable trap (Roblox-only)
    L("            local " .. _iobj .. " = " .. NAME_RAWGET .. "(" .. NAME_GENV .. "," .. DS("Instance") .. ")")
    L("            if " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " and " .. _iobj .. " ~= nil then")
    L("                local " .. _inew .. " = " .. _iobj .. "[" .. DS("new") .. "]")
    L("                if " .. NAME_TYPE .. "(" .. _inew .. ") ~= " .. _k_fn .. " or not " .. NAME_ISCFN .. "(" .. _inew .. ") then")
    L("                    " .. _rbx_pass .. " = false")
    L("                else")
    L("                    local _okf," .. _fld .. " = " .. NAME_PCALL .. "(" .. _inew .. "," .. DS("Folder") .. ")")
    L("                    if _okf and " .. _fld .. " ~= nil then")
    L("                        if " .. NAME_TYPE .. "(" .. _fld .. ") ~= " .. _t_ud .. " or " .. NAME_TYPOF .. "(" .. _fld .. ") ~= " .. _t_inst .. " then " .. _rbx_pass .. " = false end")
    L("                        local _okcp = " .. NAME_PCALL .. "(function() " .. _fld .. "[" .. DS("Parent") .. "] = " .. _fld .. " end)")
    L("                        if _okcp then " .. _rbx_pass .. " = false end")
    L("                        if " .. NAME_GRMT .. " and " .. _gobj .. " ~= nil then")
    L("                            local _om1,_m1 = " .. NAME_PCALL .. "(" .. NAME_GRMT .. "," .. _gobj .. ")")
    L("                            local _om2,_m2 = " .. NAME_PCALL .. "(" .. NAME_GRMT .. "," .. _fld .. ")")
    L("                            if _om1 and _om2 and " .. NAME_TYPE .. "(_m1) == " .. _k_tbl .. " and " .. NAME_TYPE .. "(_m2) == " .. _k_tbl .. " then")
    L("                                if not (" .. (NAME_RAWEQ and (NAME_RAWEQ .. "(_m1,_m2)") or "_m1==_m2") .. ") then " .. _rbx_pass .. " = false end")
    L("                            end")
    L("                        end")
    L("                        local _df = " .. _fld .. "[" .. DS("Destroy") .. "] if " .. NAME_TYPE .. "(_df) == " .. _k_fn .. " then " .. NAME_PCALL .. "(_df," .. _fld .. ") end")
    L("                    end")
    L("                end")
    L("            end")
    L("        end")
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. _rbx_pass .. " and " .. obf_num(GP[29]) .. " or " .. obf_num(0) .. ")")

    -- GP[30]: C19 debug hook sentinel + pcall/xpcall call-stack source frame check
    L("        local " .. GMN_C19 .. " = true")
    L("        if " .. NAME_SETHK .. " and " .. NAME_GHOOK .. " then")
    L("            local " .. GMN_HOK .. " = function() end")
    L("            " .. NAME_SETHK .. "(" .. GMN_HOK .. "," .. DS("l") .. ",0)")
    L("            local " .. GMN_HK .. " = " .. NAME_GHOOK .. "()")
    L("            " .. NAME_SETHK .. "()")
    L("            " .. GMN_C19 .. " = (" .. GMN_HK .. " == " .. GMN_HOK .. ")")
    L("        end")
    do
        local _mysrc = mangle()
        local _spok  = mangle()
        local _xsok  = mangle()
        local _mi    = mangle()
        L("        if " .. _use_di .. " and " .. NAME_ISCFN .. "(" .. NAME_DINFO .. ") then")
        L("            local _okd," .. _mysrc .. " = " .. NAME_PCALL .. "(" .. NAME_DINFO .. ",1," .. _k_s .. ")")
        L("            if _okd and " .. NAME_TYPE .. "(" .. _mysrc .. ") == " .. _k_str .. " and " .. _mysrc .. " ~= '' then")
        L("                local " .. _spok .. " = true")
        L("                local _cp = " .. NAME_PCALL .. "(function() if " .. NAME_DINFO .. "(1," .. _k_s .. ")~=" .. _mysrc .. " or " .. NAME_DINFO .. "(2," .. _k_s .. ")~=" .. _k_c .. " or " .. NAME_DINFO .. "(3," .. _k_s .. ")~=" .. _mysrc .. " then " .. _spok .. "=false end end)")
        L("                if not _cp or not " .. _spok .. " then " .. GMN_C19 .. " = false end")
        L("                if " .. NAME_XPCALL .. " then")
        L("                    local " .. _xsok .. " = true")
        L("                    local _cx = " .. NAME_XPCALL .. "(function() if " .. NAME_DINFO .. "(1," .. _k_s .. ")~=" .. _mysrc .. " or " .. NAME_DINFO .. "(2," .. _k_s .. ")~=" .. _k_c .. " or " .. NAME_DINFO .. "(3," .. _k_s .. ")~=" .. _mysrc .. " then " .. _xsok .. "=false end end,function()end)")
        L("                    if not _cx or not " .. _xsok .. " then " .. GMN_C19 .. " = false end")
        L("                end")
        L("            end")
        L("        elseif " .. _use_gi .. " and " .. NAME_ISCFN .. "(" .. NAME_GINFO .. ") then")
        L("            local _oki," .. _mi .. " = " .. NAME_PCALL .. "(" .. NAME_GINFO .. ",1," .. _k_S .. ")")
        L("            if _oki and " .. _mi .. " and " .. _mi .. "[" .. _k_what .. "] == " .. _k_Lua .. " and " .. _mi .. "[" .. _k_src .. "] then")
        L("                local " .. _mysrc .. " = " .. _mi .. "[" .. _k_src .. "]")
        L("                local " .. _spok .. " = true")
        L("                local _cp = " .. NAME_PCALL .. "(function() local _i1=" .. NAME_GINFO .. "(1," .. _k_S .. ") local _i2=" .. NAME_GINFO .. "(2," .. _k_S .. ") local _i3=" .. NAME_GINFO .. "(3," .. _k_S .. ") if not _i1 or not _i2 or not _i3 or _i1[" .. _k_src .. "]~=" .. _mysrc .. " or _i2[" .. _k_what .. "]~=" .. _k_C_ch .. " or _i3[" .. _k_src .. "]~=" .. _mysrc .. " then " .. _spok .. "=false end end)")
        L("                if not _cp or not " .. _spok .. " then " .. GMN_C19 .. " = false end")
        L("            end")
        L("        end")
    end
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. GMN_C19 .. " and " .. obf_num(GP[30]) .. " or " .. obf_num(0) .. ")")

    -- GP[31]: C20 debug.getlocal / debug.getupvalue not Lua-wrapped
    L("        local " .. GMN_C20 .. " = true")
    L("        if " .. NAME_GLOCAL .. " and not " .. NAME_ISCFN .. "(" .. NAME_GLOCAL .. ") then " .. GMN_C20 .. " = false end")
    L("        if " .. NAME_GUPVAL .. " and not " .. NAME_ISCFN .. "(" .. NAME_GUPVAL .. ") then " .. GMN_C20 .. " = false end")
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + (" .. GMN_C20 .. " and " .. obf_num(GP[31]) .. " or " .. obf_num(0) .. ")")

    -- GP[32]: Cross-gate lock: Gate 1 must equal BASE_G
    L("        " .. NAME_G2 .. " = " .. NAME_G2 .. " + ((" .. NAME_G .. " == " .. obf_num(base_g) .. ") and " .. obf_num(GP[32]) .. " or " .. obf_num(0) .. ")")

    L("    end")
end

return M
