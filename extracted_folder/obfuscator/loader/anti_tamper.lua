
local M = {}

function M.emit(L, N, gate_primes)
    local DS      = N.DS
    local obf_num = N.obf_num
    local GP      = gate_primes

    local NAME_G       = N.NAME_G
    local NAME_PCALL   = N.NAME_PCALL
    local NAME_ERROR   = N.NAME_ERROR
    local NAME_TOSTR   = N.NAME_TOSTR
    local NAME_RAND    = N.NAME_RAND
    local NAME_TYPE    = N.NAME_TYPE
    local NAME_GENV    = N.NAME_GENV
    local NAME_DUMP    = N.NAME_DUMP
    local NAME_BYTE    = N.NAME_BYTE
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
    local GMN_RBXOK  = N.GMN_RBXOK
    local GMN_C6     = N.GMN_C6
    local GMN_MT     = N.GMN_MT
    local GMN_GP     = N.GMN_GP
    local GMN_C7     = N.GMN_C7
    local GMN_C12    = N.GMN_C12
    local GMN_C13    = N.GMN_C13
    local GMN_C14    = N.GMN_C14
    local GMN_C15    = N.GMN_C15
    local GMN_RSVC   = N.GMN_RSVC
    local GMN_CONN   = N.GMN_CONN
    local GMN_TYP    = N.GMN_TYP
    local GMN_C16    = N.GMN_C16
    local GMN_C17    = N.GMN_C17
    local GMN_C18    = N.GMN_C18
    local GMN_C19    = N.GMN_C19
    local GMN_HOK    = N.GMN_HOK
    local GMN_HK     = N.GMN_HK
    local GMN_C20    = N.GMN_C20
    local GMN_GLOK   = N.GMN_GLOK
    local GMN_PMT    = N.GMN_PMT
    local GMN_TOBJ   = N.GMN_TOBJ
    local GMN_FENV1  = N.GMN_FENV1
    local GMN_FEMT   = N.GMN_FEMT

    L("    local " .. NAME_G .. " = 0")
    L("    do")

    local _larg    = NAME_CHR2 .. "(" .. obf_num(108) .. ")"
    local _lua_what = NAME_CHR2 .. "(" .. obf_num(76) .. ").."
                   .. NAME_CHR2 .. "(" .. obf_num(117) .. ").."
                   .. NAME_CHR2 .. "(" .. obf_num(97) .. ")"

    -- C1: pcall is a C closure
    L("        local " .. GMN_OK .. ", " .. GMN_INFO .. " = " .. NAME_PCALL
        .. "(" .. NAME_GINFO .. ", " .. NAME_PCALL .. ")")
    L("        local " .. GMN_CV .. " = " .. NAME_CHR2 .. "(" .. obf_num(67) .. ")")
    L("        local " .. GMN_C1 .. " = (not " .. NAME_GINFO .. ") or (" .. GMN_OK
        .. " and " .. GMN_INFO .. " and (" .. GMN_INFO .. "[" .. DS("what") .. "] == " .. GMN_CV
        .. " or " .. GMN_INFO .. "[" .. DS("what") .. "] == " .. _lua_what .. "))")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C1 .. " and " .. obf_num(GP[1]) .. " or 0)")

    -- C2: error round-trip
    L("        local " .. GMN_ID .. " = " .. SENTINEL .. " .. " .. NAME_TOSTR
        .. "(" .. NAME_RAND .. "(1,1000000000)) .. " .. NAME_TOSTR
        .. "(" .. NAME_RAND .. "(1,1000000000))")
    L("        local " .. GMN_ES .. ", " .. GMN_EM .. " = " .. NAME_PCALL
        .. "(" .. NAME_ERROR .. ", " .. GMN_ID .. ", 0)")
    L("        local " .. GMN_C2 .. " = (not " .. GMN_ES .. ") and "
        .. NAME_TOSTR .. "(" .. GMN_EM .. "):find(" .. GMN_ID .. ", 1, true) ~= nil")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C2 .. " and " .. obf_num(GP[2]) .. " or 0)")

    -- C3: relative-line anti-beautifier
    local _larg_sl = NAME_CHR2 .. "(" .. obf_num(83) .. ").." .. NAME_CHR2 .. "(" .. obf_num(108) .. ")"
    L("        local " .. GMN_LN .. " = 0")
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
    L("        " .. NAME_G .. " = " .. NAME_G .. " + ((" .. GMN_LN .. " <= 20) and " .. obf_num(GP[3]) .. " or 0)")

    -- C4: string.dump succeeds on Lua fn, fails on C stdlib fns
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
    L("                    " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_WC .. " and 0 or " .. obf_num(GP[5]) .. ")")
    L("                end")

    local _ds_labels = {
        N.NAME_BYTE, N.NAME_SUB, N.NAME_CHR2, N.NAME_TCAT,
        N.NAME_TUNP, N.NAME_TOSTR, N.NAME_TYPE, N.NAME_PCALL, N.NAME_ERROR,
    }
    local _gpi = 5
    for _, lf in ipairs(_ds_labels) do
        _gpi = _gpi + 1
        local p = obf_num(GP[_gpi])
        L('                do local _ds=' .. NAME_PCALL .. '(' .. NAME_DUMP .. ',' .. lf
            .. ') ' .. NAME_G .. '=' .. NAME_G .. '+(_ds and ' .. p .. ' or 0) end')
    end

    L("            end")
    L("        end")

    -- C6: Roblox __namecall metatable integrity
    L("        local " .. GMN_RBXOK .. " = false")
    L("        if " .. NAME_GENV .. " and " .. NAME_GENV .. "[" .. DS("game") .. "] then")
    L("            " .. GMN_RBXOK .. " = " .. NAME_PCALL .. "(" .. NAME_GENV
        .. "[" .. DS("game") .. "][" .. DS("IsA") .. "], " .. NAME_GENV
        .. "[" .. DS("game") .. "], " .. DS("DataModel") .. ")")
    L("        end")
    L("        local " .. GMN_C6 .. " = true")
    L("        if " .. GMN_RBXOK .. " and " .. NAME_GRMT .. " and " .. NAME_GENV
        .. " and " .. NAME_GENV .. "[" .. DS("game") .. "] then")
    L("            local " .. GMN_OK .. ", " .. GMN_MT .. " = " .. NAME_PCALL
        .. "(" .. NAME_GRMT .. ", game)")
    L("            " .. GMN_C6 .. " = (not " .. GMN_OK .. ") or " .. GMN_MT .. " == nil"
        .. " or " .. NAME_TYPOF .. "(" .. GMN_MT .. ") ~= " .. DS("table")
        .. " or (" .. NAME_RAWGET .. "(" .. GMN_MT .. ", " .. DS("__namecall") .. ") ~= nil"
        .. " or " .. NAME_RAWGET .. "(" .. GMN_MT .. ", " .. DS("__index") .. ") ~= nil"
        .. " or " .. NAME_RAWGET .. "(" .. GMN_MT .. ", " .. DS("__newindex") .. ") ~= nil)")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C6 .. " and 0 or " .. obf_num(GP[15]) .. ")")

    -- C7: _G.pcall == upvalue pcall
    L("        local " .. GMN_GP .. " = " .. NAME_GENV .. " and " .. NAME_GENV
        .. "[" .. DS("pcall") .. "]")
    L("        local " .. GMN_C7 .. " = (" .. GMN_GP .. " == nil or " .. GMN_GP
        .. " == " .. NAME_PCALL .. " or " .. NAME_TYPE .. "(" .. GMN_GP
        .. ") == " .. DS("function") .. ")")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C7 .. " and 0 or " .. obf_num(GP[16]) .. ")")

    -- C12: rawget pcall match
    L("        local " .. GMN_C12 .. " = true")
    L("        if " .. NAME_GENV .. " then")
    L("            local " .. GMN_GP .. " = " .. NAME_RAWGET
        .. "(" .. NAME_GENV .. ", " .. DS("pcall") .. ")")
    L("            " .. GMN_C12 .. " = (" .. GMN_GP .. " == nil or " .. GMN_GP
        .. " == " .. NAME_PCALL .. " or " .. NAME_TYPE .. "(" .. GMN_GP
        .. ") == " .. DS("function") .. ")")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C12 .. " and 0 or " .. obf_num(GP[17]) .. ")")

    -- C13: Roblox Enum completeness
    L("        local " .. GMN_C13 .. " = true")
    L("        if " .. NAME_GENV .. " and " .. NAME_GENV .. "[" .. DS("Enum") .. "] then")
    L("            " .. GMN_C13 .. " = " .. NAME_GENV .. "[" .. DS("Enum") .. "]["
        .. DS("SizeConstraint") .. "] ~= nil")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C13 .. " and 0 or " .. obf_num(GP[18]) .. ")")

    -- C14: typeof(RBXScriptConnection)
    L("        local " .. GMN_C14 .. " = true")
    L("        if " .. NAME_TYPOF .. " ~= " .. NAME_TYPE .. " then")
    L("            local " .. GMN_RSVC .. " = " .. NAME_GENV .. "[" .. DS("game") .. "] and "
        .. NAME_GENV .. "[" .. DS("game") .. "][" .. DS("GetService") .. "] and "
        .. NAME_GENV .. "[" .. DS("game") .. "][" .. DS("GetService") .. "]("
        .. NAME_GENV .. "[" .. DS("game") .. "], " .. DS("RunService") .. ")")
    L("            local " .. GMN_OK .. " = false local " .. GMN_CONN .. " = nil")
    L("            if " .. GMN_RSVC .. " then")
    L("                local hb = " .. GMN_RSVC .. "[" .. DS("Heartbeat") .. "]")
    L("                if hb then " .. GMN_OK .. ", " .. GMN_CONN .. " = " .. NAME_PCALL
        .. "(hb[" .. DS("Connect") .. "], hb, function()end) end")
    L("            end")
    L("            if " .. GMN_OK .. " and " .. GMN_CONN .. " then")
    L("                local " .. GMN_OK .. ", " .. GMN_TYP .. " = " .. NAME_PCALL
        .. "(" .. NAME_TYPOF .. ", " .. GMN_CONN .. ")")
    L("                if " .. GMN_OK .. " then " .. GMN_C14 .. " = (" .. GMN_TYP
        .. " == " .. DS("RBXScriptConnection") .. " or " .. GMN_TYP .. " == " .. DS("userdata") .. ") end")
    L("                " .. NAME_PCALL .. "(" .. GMN_CONN .. "[" .. DS("Disconnect")
        .. "], " .. GMN_CONN .. ")")
    L("            end")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C14 .. " and 0 or " .. obf_num(GP[19]) .. ")")

    -- C15: placeholder slot (GP[20] pre-allocated, contributes 0 to gate)
    L("        local " .. GMN_C15 .. " = true")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + 0")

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
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C16 .. " and " .. obf_num(GP[21]) .. " or 0)")

    -- C17: spy-env __newindex detection via string.dump
    L("        local " .. GMN_C17 .. " = true")
    L("        if " .. NAME_DUMP .. " then")
    L("            local " .. GMN_OK .. " = " .. NAME_PCALL
        .. "(" .. NAME_DUMP .. "," .. NAME_PCALL .. ")")
    L("            " .. GMN_C17 .. " = not " .. GMN_OK)
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C17 .. " and " .. obf_num(GP[22]) .. " or 0)")

    -- C18: fenv metatable check
    L("        local " .. GMN_C18 .. " = true")
    L("        do")
    L("            local " .. GMN_FENV1 .. " = " .. NAME_GETFNV
        .. " and " .. NAME_GETFNV .. "(1)")
    L("            if " .. GMN_FENV1 .. " then")
    L("                local " .. GMN_FEMT .. " = " .. NAME_GETMT
        .. "(" .. GMN_FENV1 .. ")")
    L("                if " .. GMN_FEMT .. " then " .. GMN_C18 .. " = ("
        .. NAME_RAWGET .. "(" .. GMN_FEMT .. "," .. DS("__newindex") .. ") == nil) end")
    L("            end")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C18 .. " and 0 or " .. obf_num(GP[23]) .. ")")

    -- C19: debug hook interface not hijacked.
    -- Install a sentinel via sethook, then gethook() must return exactly that sentinel.
    -- If an attacker has wrapped sethook/gethook (to spy on locals/upvalues), the
    -- returned fn won't match → g += GP[24] → key mixing corrupts both keys.
    -- Guard: on Roblox / executors debug.sethook is absent → skip → C19 stays true.
    L("        local " .. GMN_C19 .. " = true")
    L("        if " .. NAME_SETHK .. " and " .. NAME_GHOOK .. " then")
    L("            local " .. GMN_HOK .. " = function() end")
    L("            " .. NAME_SETHK .. "(" .. GMN_HOK .. "," .. DS("l") .. ",0)")
    L("            local " .. GMN_HK .. " = " .. NAME_GHOOK .. "()")
    L("            " .. NAME_SETHK .. "()")
    L("            " .. GMN_C19 .. " = (" .. GMN_HK .. " == " .. GMN_HOK .. ")")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C19 .. " and 0 or " .. obf_num(GP[24]) .. ")")

    -- C20: debug.getlocal / debug.getupvalue not replaced with Lua wrappers.
    -- On clean Lua 5.4 both are C functions → string.dump fails on them.
    -- An attacker wrapping either with a Lua spy function makes it dumpable.
    -- Guard: string.dump absent (most executors) → NAME_DUMP nil → check skipped.
    L("        local " .. GMN_C20 .. " = true")
    L("        if " .. NAME_DUMP .. " then")
    L("            if " .. NAME_GLOCAL .. " then")
    L("                do local " .. GMN_GLOK .. " = " .. NAME_PCALL
        .. "(" .. NAME_DUMP .. "," .. NAME_GLOCAL .. ")")
    L("                " .. GMN_C20 .. " = " .. GMN_C20 .. " and not " .. GMN_GLOK .. " end")
    L("            end")
    L("            if " .. NAME_GUPVAL .. " then")
    L("                do local " .. GMN_GLOK .. " = " .. NAME_PCALL
        .. "(" .. NAME_DUMP .. "," .. NAME_GUPVAL .. ")")
    L("                " .. GMN_C20 .. " = " .. GMN_C20 .. " and not " .. GMN_GLOK .. " end")
    L("            end")
    L("        end")
    L("        " .. NAME_G .. " = " .. NAME_G .. " + (" .. GMN_C20 .. " and 0 or " .. obf_num(GP[25]) .. ")")

    L("    end")
end

return M
