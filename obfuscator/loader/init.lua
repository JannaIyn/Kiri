
local names_mod    = require('obfuscator.loader.names')
local vm_patch_mod = require('obfuscator.loader.vm_patch')
local blob_mod     = require('obfuscator.loader.blob')
local at_mod       = require('obfuscator.loader.anti_tamper')
local minifier_mod = require('obfuscator.loader.minifier')
local vm_mod       = require('obfuscator.vm.source')
local cg           = require('obfuscator.vm.codegen')

local M = {}

function M.build(params)
    local enc        = params.enc
    local key1       = params.key1
    local key2       = params.key2
    local key3       = params.key3
    local master_key = params.master_key
    local tags       = params.tags
    local opx_seed   = params.opx_seed
    local opc_pool   = params.opc_pool
    local level      = params.level

    local N = names_mod.new(level)
    local mangle            = N.mangle
    local obf_num           = N.obf_num
    local DS                = N.DS
    local loader_opaque_true  = N.loader_opaque_true
    local loader_opaque_false = N.loader_opaque_false

    local vm_src, dec_src = vm_patch_mod.patch(vm_mod.VM_SOURCE, cg.DECODER_SOURCE, N, opc_pool, params.dec_cfg, params.decoy_opcs)

    -- Pre-allocate 32 gate primes BEFORE building blob so we can derive BASE_G and BASE_G2.
    -- Gate 1 universal passes: 1, 2, 3, 21, 25, 26, 27
    -- Gate 2 universal passes: 22, 23, 24, 28, 29, 30, 31, 32
    local _gate_primes = {}
    for _ = 1, 32 do _gate_primes[#_gate_primes + 1] = N.nextP_value() end
    local _BASE_G  = _gate_primes[1] + _gate_primes[2] + _gate_primes[3]
                  + _gate_primes[21] + _gate_primes[25] + _gate_primes[26] + _gate_primes[27]
    local _BASE_G2 = _gate_primes[22] + _gate_primes[23] + _gate_primes[24]
                  + _gate_primes[28] + _gate_primes[29] + _gate_primes[30]
                  + _gate_primes[31] + _gate_primes[32]

    local blob_data  = blob_mod.build(enc, key1, key2, key3, master_key, level, N, _BASE_G)
    local chunks     = blob_data.chunks
    local N_CHUNKS   = chunks.n
    -- Obfuscate tag values so they don't appear as a readable comma-separated list
    local _tag_exprs = {}
    for _, tv in ipairs(tags) do _tag_exprs[#_tag_exprs + 1] = obf_num(tv) end
    local tag_lit = "{" .. table.concat(_tag_exprs, ",") .. "}"

    local out_lines = {}
    local function L(s) out_lines[#out_lines+1] = s end

    local function emit_dead_block(indent)
        L(indent .. "if " .. loader_opaque_false() .. " then")
        local reps = math.random(2, 4)
        local prev = nil
        for _ = 1, reps do
            local nm   = mangle()
            local expr = prev
                and (prev .. "+" .. obf_num(math.random(1, 999)))
                or  obf_num(math.random(0, 65535))
            L(indent .. "    local " .. nm .. "=" .. expr)
            prev = nm
        end
        L(indent .. "end")
    end

    L("return (function()")
    L("    local " .. N.NAME_ANK1 .. " = #tostring(true)")
    L("    local " .. N.NAME_ANK2 .. " = #type(false)")
    do
        local _ci = mangle()
        local _cf = mangle()
        L("    local " .. N.NAME_CHAR .. " = {}")
        if math.random(2) == 1 then
            L("    do local " .. _cf .. "=string.char for " .. _ci .. "=" .. obf_num(0) .. "," .. obf_num(255) .. " do " .. N.NAME_CHAR .. "[" .. _ci .. "]=" .. _cf .. "(" .. _ci .. ") end end")
        else
            L("    do local " .. _cf .. "=string.char for " .. _ci .. "=" .. obf_num(255) .. "," .. obf_num(0) .. ",-1 do " .. N.NAME_CHAR .. "[" .. _ci .. "]=" .. _cf .. "(" .. _ci .. ") end end")
        end
    end
    L("    local " .. N.NAME_NALPHA .. " = " .. '"' .. N._NA_STR .. '"')

    do
        local _li   = mangle()
        local _ss   = mangle()
        local _mf   = mangle()
        local _dn   = mangle()
        local _dr   = mangle()
        local _dv0  = mangle()
        local _dv1  = mangle()
        local _dv2  = mangle()
        local _dv3  = mangle()
        local _db0  = mangle()
        local _db1  = mangle()
        local _db2  = mangle()
        local _doff = mangle()
        local _dstp = mangle()
        local _pos  = mangle()
        L("    local " .. N.NAME_NATAB .. " = {}")
        L("    do local " .. _ss .. "=string.sub local " .. _li .. "=1 while " .. _li .. "<=64 do "
            .. N.NAME_NATAB .. "[" .. _ss .. "(" .. N.NAME_NALPHA .. "," .. _li .. "," .. _li .. ")]=" .. _li .. "-1 "
            .. _li .. "=" .. _li .. "+1 end end")
        L("    local function " .. N.NAME_DS .. "(s)")
        L("        local " .. _ss .. "=string.sub local " .. _mf .. "=math.floor")
        L("        local " .. _dn .. "=" .. N.NAME_NATAB .. "[" .. _ss .. "(s,1,1)]")
        L("        local " .. _doff .. "=" .. obf_num(N.NAME_DOFF))
        L("        local " .. _dstp .. "=" .. obf_num(N.NAME_DSTEP))
        L("        local " .. _dr .. "=''")
        L("        local " .. _pos .. "=0")
        L("        local " .. _li .. "=2 while " .. _li .. "<=#s do")
        L("            local " .. _dv0 .. "=" .. N.NAME_NATAB .. "[" .. _ss .. "(s," .. _li .. "," .. _li .. ")] or 0")
        L("            local " .. _dv1 .. "=" .. N.NAME_NATAB .. "[" .. _ss .. "(s," .. _li .. "+1," .. _li .. "+1)] or 0")
        L("            local " .. _dv2 .. "=" .. N.NAME_NATAB .. "[" .. _ss .. "(s," .. _li .. "+2," .. _li .. "+2)] or 0")
        L("            local " .. _dv3 .. "=" .. N.NAME_NATAB .. "[" .. _ss .. "(s," .. _li .. "+3," .. _li .. "+3)] or 0")
        L("            local " .. _db0 .. "=" .. _dv0 .. "*4+" .. _mf .. "(" .. _dv1 .. "/16)")
        L("            local " .. _db1 .. "=(" .. _dv1 .. "%16)*16+" .. _mf .. "(" .. _dv2 .. "/4)")
        L("            local " .. _db2 .. "=(" .. _dv2 .. "%4)*64+" .. _dv3)
        L("            " .. _pos .. "=" .. _pos .. "+1 " .. _dr .. "=" .. _dr .. ".." .. N.NAME_CHAR .. "[(" .. _db0 .. "-" .. _doff .. "-" .. _pos .. "*" .. _dstp .. ")%256]")
        L("            if #" .. _dr .. "<" .. _dn .. " then " .. _pos .. "=" .. _pos .. "+1 " .. _dr .. "=" .. _dr .. ".." .. N.NAME_CHAR .. "[(" .. _db1 .. "-" .. _doff .. "-" .. _pos .. "*" .. _dstp .. ")%256] end")
        L("            if #" .. _dr .. "<" .. _dn .. " then " .. _pos .. "=" .. _pos .. "+1 " .. _dr .. "=" .. _dr .. ".." .. N.NAME_CHAR .. "[(" .. _db2 .. "-" .. _doff .. "-" .. _pos .. "*" .. _dstp .. ")%256] end")
        L("            " .. _li .. "=" .. _li .. "+4")
        L("        end")
        L("        return " .. _dr)
        L("    end")
    end

    local _regulars = {
        function() L("    local " .. N.NAME_PCALL  .. " = pcall") end,
        function() L("    local " .. N.NAME_XPCALL .. " = xpcall") end,
        function() L("    local " .. N.NAME_ERROR  .. " = error") end,
        function() L("    local " .. N.NAME_TOSTR  .. " = tostring") end,
        function() L("    local " .. N.NAME_TONUM  .. " = tonumber") end,
        function() L("    local " .. N.NAME_RAND   .. " = math.random") end,
        function() L("    local " .. N.NAME_TYPE   .. " = type") end,
        function() L("    local " .. N.NAME_RAWGET .. " = (function(_rg) return function(t,k) local ok,v=pcall(_rg,t,k) if ok then return v end return nil end end)(rawget)") end,
        function() L("    local " .. N.NAME_STR    .. " = string") end,
        function() L("    local " .. N.NAME_DBG    .. " = debug") end,
        function() L("    local " .. N.NAME_TBL    .. " = table") end,
        function() L("    local " .. N.NAME_GENV   .. " = _ENV or (getfenv and (getfenv(1) or getfenv(0))) or _G") end,
        function() L("    local " .. N.NAME_DUMP   .. " = " .. N.NAME_STR  .. " and " .. N.NAME_STR  .. "[" .. DS("dump")    .. "]") end,
        function() L("    local " .. N.NAME_BYTE   .. " = " .. N.NAME_STR  .. " and " .. N.NAME_STR  .. "[" .. DS("byte")    .. "]") end,
        function() L("    local " .. N.NAME_SUB    .. " = " .. N.NAME_STR  .. " and " .. N.NAME_STR  .. "[" .. DS("sub")     .. "]") end,
        function() L("    local " .. N.NAME_CHR2   .. " = " .. N.NAME_STR  .. " and " .. N.NAME_STR  .. "[" .. DS("char")    .. "]") end,
        function() L("    local " .. N.NAME_TCAT   .. " = " .. N.NAME_TBL  .. " and " .. N.NAME_TBL  .. "[" .. DS("concat")  .. "]") end,
        function() L("    local " .. N.NAME_TUNP   .. " = (" .. N.NAME_TBL .. " and " .. N.NAME_TBL  .. "[" .. DS("unpack")  .. "]) or unpack") end,
        function() L("    local " .. N.NAME_GINFO  .. " = " .. N.NAME_DBG  .. " and " .. N.NAME_DBG  .. "[" .. DS("getinfo") .. "]") end,
        function() L("    local " .. N.NAME_GHOOK  .. " = " .. N.NAME_DBG  .. " and " .. N.NAME_DBG  .. "[" .. DS("gethook")  .. "]") end,
        function() L("    local " .. N.NAME_SETHK  .. " = " .. N.NAME_DBG  .. " and " .. N.NAME_DBG  .. "[" .. DS("sethook")  .. "]") end,
        function() L("    local " .. N.NAME_GLOCAL .. " = " .. N.NAME_DBG  .. " and " .. N.NAME_DBG  .. "[" .. DS("getlocal") .. "]") end,
        function() L("    local " .. N.NAME_GUPVAL .. " = " .. N.NAME_DBG  .. " and " .. N.NAME_DBG  .. "[" .. DS("getupvalue") .. "]") end,
        function() L("    local " .. N.NAME_DINFO  .. " = " .. N.NAME_DBG  .. " and " .. N.NAME_DBG  .. "[" .. DS("info")     .. "]") end,
        function() L("    local " .. N.NAME_GRMT   .. " = " .. N.NAME_GENV .. "[" .. DS("getrawmetatable") .. "]") end,
        function() L("    local " .. N.NAME_TYPOF  .. " = " .. N.NAME_GENV .. "[" .. DS("typeof") .. "] or " .. N.NAME_TYPE) end,
        function() L("    local " .. N.NAME_SETMT  .. " = " .. N.NAME_GENV .. "[" .. DS("setmetatable") .. "]") end,
        function() L("    local " .. N.NAME_GETMT  .. " = " .. N.NAME_GENV .. "[" .. DS("getmetatable") .. "]") end,
        function() L("    local " .. N.NAME_GETFNV .. " = " .. N.NAME_GENV .. "[" .. DS("getfenv") .. "]") end,
        function() L("    local " .. N.NAME_SETFNV .. " = " .. N.NAME_GENV .. "[" .. DS("setfenv") .. "]") end,
        function() L("    local " .. N.NAME_ISCC   .. " = " .. N.NAME_GENV .. "[" .. DS("iscclosure") .. "]") end,
        function() L("    local " .. N.NAME_ISLC   .. " = " .. N.NAME_GENV .. "[" .. DS("islclosure") .. "]") end,
        function() L("    local " .. N.NAME_RAWEQ  .. " = rawequal") end,
        function() L("    local " .. N.NAME_ISHOOK .. " = " .. N.NAME_GENV .. "[" .. DS("isfunctionhooked") .. "]") end,
        function() L("    local " .. N.NAME_ISEXC  .. " = " .. N.NAME_GENV .. "[" .. DS("isexecutorclosure") .. "] or " .. N.NAME_GENV .. "[" .. DS("checkclosure") .. "]") end,
        function() L("    local " .. N.NAME_GRENV  .. " = " .. N.NAME_GENV .. "[" .. DS("getrenv") .. "]") end,
    }
    local N_REG = #_regulars
    for ci = 1, N_CHUNKS do chunks[ci].reg_slot = math.random(1, N_REG) end

    local _junk_count = (level >= 3) and math.random(5, 8)
                     or (level >= 2) and math.random(3, 5)
                     or math.random(2, 3)
    local _junk_names = {}
    for _ = 1, _junk_count do _junk_names[#_junk_names+1] = mangle() end

    local _junk_exprs = {
        function() return obf_num(math.random(0, 65535)) end,
        function()
            local ops = {" + ", " - ", " * "}
            return obf_num(math.random(1, 300)) .. ops[math.random(3)] .. obf_num(math.random(1, 300))
        end,
        function() return obf_num(math.random(0, 255)) .. " % " .. obf_num(math.random(2, 127)) end,
        function()
            local bools = {
                "true","false","not false","true and true",
                "false or true","not (false and true)",
                "true and not false","false or not true",
            }
            return bools[math.random(#bools)]
        end,
        function()
            local cmps = {" == "," ~= "," <= "," >= "," < "," > "}
            return obf_num(math.random(1, 999)) .. cmps[math.random(#cmps)] .. obf_num(math.random(1, 999))
        end,
        function()
            return obf_num(math.random(1, 127)) .. " * " .. obf_num(math.random(1, 4))
                   .. " - " .. obf_num(math.random(0, 8))
        end,
        function()
            local gates = {
                "(true and not false)","(false or not true)",
                "(not (true and false))","(not false and true)",
            }
            return gates[math.random(#gates)]
                   .. " and " .. obf_num(math.random(1, 99))
                   .. " or "  .. obf_num(math.random(1, 99))
        end,
        function()
            local ops = {"+","-"}
            return obf_num(math.random(1, 100))
                   .. ops[math.random(2)] .. obf_num(math.random(1, 100))
                   .. ops[math.random(2)] .. obf_num(math.random(1, 100))
        end,
        function()
            local v  = math.random(0, 255)
            local sh = math.random(1, 7)
            return "math.floor(" .. obf_num(v) .. " / " .. obf_num(2 ^ sh) .. ")"
        end,
    }
    local function _rand_junk_expr() return _junk_exprs[math.random(#_junk_exprs)]() end

    local _junk_at = {}
    for ji = 1, _junk_count do
        local slot = math.random(1, N_REG)
        if not _junk_at[slot] then _junk_at[slot] = {} end
        _junk_at[slot][#_junk_at[slot]+1] = _junk_names[ji]
    end

    for ri = 1, N_REG do
        _regulars[ri]()
        for ci = 1, N_CHUNKS do
            if chunks[ci].reg_slot == ri then
                L("    local " .. chunks[ci].name_str .. " = " .. chunks[ci].strliteral)
            end
        end
        if _junk_at[ri] then
            for _, jn in ipairs(_junk_at[ri]) do
                local roll = math.random(5)
                if roll == 1 then
                    L("    if " .. loader_opaque_true() .. " then")
                    L("        local " .. jn .. "=" .. _rand_junk_expr())
                    L("    end")
                else
                    L("    local " .. jn .. "=" .. _rand_junk_expr())
                end
            end
        end
        if math.random((level >= 2) and 4 or 8) == 1 then emit_dead_block("    ") end
    end

    at_mod.emit_gate1(L, N, _gate_primes)

    do
        local _n_dead = math.random(1, 2)
        for _ = 1, _n_dead do emit_dead_block("    ") end
    end

    for ci = 1, N_CHUNKS do
        local MN2 = chunks[ci].name_nib
        L("    local " .. MN2 .. "={} for i=1,64 do "
          .. MN2 .. "[" .. N.NAME_BYTE .. "(" .. chunks[ci].alpha_str .. ",i)]=i-1 end")
    end

    L("    local " .. N.NAME_BLOB .. " = {}")
    local _cumoff = 0
    for ci = 1, N_CHUNKS do
        local cend = _cumoff + chunks[ci].cblen
        local SN   = chunks[ci].name_str
        local MN   = chunks[ci].name_nib
        L("    do")
        L("        local " .. N.GMN_BP .. "=" .. obf_num(_cumoff)
            .. " local sl=#" .. SN .. " local " .. N.GMN_BI .. "=1 local " .. N.GMN_BT .. "=" .. obf_num(cend))
        L("        local q0,q1,q2,qn=0,0,0,0")
        L("        while " .. N.GMN_BI .. "<=sl and " .. N.GMN_BP .. "<" .. N.GMN_BT .. " do")
        L("            local epos=" .. N.GMN_BI .. "+255 if epos>sl then epos=sl end")
        L("            local arr={" .. N.NAME_BYTE .. "(" .. SN .. "," .. N.GMN_BI .. ",epos)}")
        L("            " .. N.GMN_BI .. "=epos+1")
        L("            for ai=1,#arr do")
        L("                local " .. N.GMN_BV .. "=" .. MN .. "[arr[ai]]")
        L("                if " .. N.GMN_BV .. "~=nil then")
        L("                    if qn==0 then q0=" .. N.GMN_BV .. ";qn=1")
        L("                    elseif qn==1 then q1=" .. N.GMN_BV .. ";qn=2")
        L("                    elseif qn==2 then q2=" .. N.GMN_BV .. ";qn=3")
        L("                    else")
        L("                        " .. N.GMN_BP .. "=" .. N.GMN_BP .. "+1;" .. N.NAME_BLOB .. "[" .. N.GMN_BP .. "]=q0*4+(q1-q1%16)/16")
        L("                        if " .. N.GMN_BP .. "<" .. N.GMN_BT .. " then")
        L("                            " .. N.GMN_BP .. "=" .. N.GMN_BP .. "+1;" .. N.NAME_BLOB .. "[" .. N.GMN_BP .. "]=(q1%16)*16+(q2-q2%4)/4")
        L("                            if " .. N.GMN_BP .. "<" .. N.GMN_BT .. " then")
        L("                                " .. N.GMN_BP .. "=" .. N.GMN_BP .. "+1;" .. N.NAME_BLOB .. "[" .. N.GMN_BP .. "]=(q2%4)*64+" .. N.GMN_BV)
        L("                            end")
        L("                        end")
        L("                        qn=0")
        L("                        if " .. N.GMN_BP .. ">=" .. N.GMN_BT .. " then break end")
        L("                    end")
        L("                end")
        L("            end")
        L("        end")
        L("    end")
        _cumoff = cend
    end

    L("    local " .. N.NAME_TAGS .. " = " .. tag_lit)

    local _i256 = mangle()
    local pd = blob_data.poly_degree
    local ma = blob_data.mask_a; local mb = blob_data.mask_b
    local mc = blob_data.mask_c; local md = blob_data.mask_d
    local _poly_rhs
    if pd == 1 then
        _poly_rhs = _i256 .. "*" .. obf_num(ma) .. "+" .. obf_num(mb) .. "+" .. N.NAME_G
    elseif pd == 2 then
        _poly_rhs = _i256 .. "*" .. _i256 .. "*" .. obf_num(mc)
                 .. "+" .. _i256 .. "*" .. obf_num(ma)
                 .. "+" .. obf_num(mb) .. "+" .. N.NAME_G
    else
        _poly_rhs = _i256 .. "*" .. _i256 .. "*" .. _i256 .. "*" .. obf_num(md)
                 .. "+" .. _i256 .. "*" .. _i256 .. "*" .. obf_num(mc)
                 .. "+" .. _i256 .. "*" .. obf_num(ma)
                 .. "+" .. obf_num(mb) .. "+" .. N.NAME_G
    end
    L("    local " .. N.NAME_BLOBH .. " = " .. obf_num(0))
    L("    do")
    L("        local " .. N.GMN_LS .. " = " .. obf_num(blob_data.lcg_seed))
    L("        local _lmul = " .. obf_num(blob_data.lcg_mul) .. " local _ladd = " .. obf_num(blob_data.lcg_add) .. " local _lmod = " .. obf_num(blob_data.lcg_mod))
    L("        local _bh = 0")
    L("        for i = 1, #" .. N.NAME_BLOB .. " do")
    L("            " .. N.GMN_LS .. " = (" .. N.GMN_LS .. " * _lmul + _ladd) % _lmod")
    L("            local " .. _i256 .. " = i % 256")
    L("            local _bv = (" .. N.NAME_BLOB .. "[i] - (" .. N.GMN_LS .. " % 256) - (" .. _poly_rhs .. ")) % 256")
    L("            " .. N.NAME_BLOB .. "[i] = _bv")
    L("            _bh = (_bh * 3 + _bv) % 256")
    L("        end")
    L("        " .. N.NAME_BLOBH .. " = _bh")
    L("    end")

    local positions = blob_data.positions
    local lens      = blob_data.lens

    L("    local " .. N.NAME_KEY1 .. " = {} for i = 1, " .. lens[1]
        .. " do " .. N.NAME_KEY1 .. "[i] = " .. N.NAME_BLOB
        .. "[i + " .. (positions[1] - 1) .. "] end")
    L("    local " .. N.NAME_KEY2 .. " = {} for i = 1, " .. lens[2]
        .. " do " .. N.NAME_KEY2 .. "[i] = " .. N.NAME_BLOB
        .. "[i + " .. (positions[2] - 1) .. "] end")
    L("    local " .. N.NAME_MK .. " = {} for i = 1, " .. lens[3]
        .. " do " .. N.NAME_MK .. "[i] = " .. N.NAME_BLOB
        .. "[i + " .. (positions[3] - 1) .. "] end")
    L("    local " .. N.NAME_ENC .. " = {} for i = 1, " .. lens[4]
        .. " do " .. N.NAME_ENC .. "[i] = " .. N.NAME_BLOB
        .. "[i + " .. (positions[4] - 1) .. "] end")
    if level >= 3 then
        L("    local " .. N.NAME_KEY3 .. " = {} for i = 1, " .. lens[5]
            .. " do " .. N.NAME_KEY3 .. "[i] = " .. N.NAME_BLOB
            .. "[i + " .. (positions[5] - 1) .. "] end")
    end

    -- Gate key mixing (second coupling point).
    -- (g - BASE_G) % 256 == 0 on a clean run → identity transform.
    -- Any other g value (tampered) → corrupts KEY1 and KEY2 before decryption.
    do
        local _gmk1 = math.random(1, 127) * 2 + 1
        local _gmk2 = math.random(1, 127) * 2 + 1
        local _gkv  = mangle()
        L("    local " .. _gkv .. " = (" .. N.NAME_G .. " - " .. obf_num(_BASE_G) .. ") % " .. obf_num(256))
        L("    for i=1,#" .. N.NAME_KEY1 .. " do " .. N.NAME_KEY1 .. "[i]=(" .. N.NAME_KEY1 .. "[i]+" .. _gkv .. "*" .. obf_num(_gmk1) .. ")%256 end")
        L("    for i=1,#" .. N.NAME_KEY2 .. " do " .. N.NAME_KEY2 .. "[i]=(" .. N.NAME_KEY2 .. "[i]+" .. _gkv .. "*" .. obf_num(_gmk2) .. ")%256 end")
    end

    L("    local " .. N.NAME_BXOR .. " = bit32 and bit32.bxor")
    L("    local " .. N.NAME_XTAB)
    L("    if not " .. N.NAME_BXOR .. " then")
    L("        " .. N.NAME_XTAB .. " = {}")
    L("        for _xa = 0, 15 do for _xb = 0, 15 do")
    L("            local _xr, _xp, _aa, _bb = 0, 1, _xa, _xb")
    L("            for _ = 1, 4 do local _u, _v = _aa % 2, _bb % 2 if _u ~= _v then _xr = _xr + _xp end _aa = (_aa - _u) / 2; _bb = (_bb - _v) / 2; _xp = _xp * 2 end")
    L("            " .. N.NAME_XTAB .. "[_xa * 16 + _xb] = _xr")
    L("        end end")
    L("    end")

    if level >= 3 then
        L("    do local kl=#" .. N.NAME_KEY3 .. " local bx=" .. N.NAME_BXOR .. " local xt=" .. N.NAME_XTAB)
        L("        if bx then for i=1,#" .. N.NAME_ENC .. " do " .. N.NAME_ENC .. "[i]=bx(" .. N.NAME_ENC .. "[i]," .. N.NAME_KEY3 .. "[((i-1)%kl)+1]) end")
        L("        else for i=1,#" .. N.NAME_ENC .. " do local a=" .. N.NAME_ENC .. "[i] local b=" .. N.NAME_KEY3 .. "[((i-1)%kl)+1] " .. N.NAME_ENC .. "[i]=xt[(a-a%16)+(b-b%16)/16]*16+xt[(a%16)*16+(b%16)] end end")
        L("    end")
    end

    L("    local function " .. N.NAME_RC4 .. "(key, data)")
    L("        local s = {}")
    L("        for i = 0, 255 do s[i] = i end")
    L("        local j = 0")
    L("        local kl = #key")
    L("        for i = 0, 255 do")
    L("            j = (j + s[i] + key[(i % kl) + 1]) % 256")
    L("            s[i], s[j] = s[j], s[i]")
    L("        end")
    L("        local out = {}")
    L("        local i, jj = 0, 0")
    L("        local bx = " .. N.NAME_BXOR .. " local xt = " .. N.NAME_XTAB)
    L("        if bx then")
    L("            for k = 1, #data do")
    L("                i = (i + 1) % 256")
    L("                jj = (jj + s[i]) % 256")
    L("                s[i], s[jj] = s[jj], s[i]")
    L("                out[k] = bx(data[k], s[(s[i] + s[jj]) % 256])")
    L("            end")
    L("        else")
    L("            for k = 1, #data do")
    L("                i = (i + 1) % 256")
    L("                jj = (jj + s[i]) % 256")
    L("                s[i], s[jj] = s[jj], s[i]")
    L("                local a, b = data[k], s[(s[i] + s[jj]) % 256]")
    L("                out[k] = xt[(a - a % 16) + (b - b % 16) / 16] * 16 + xt[(a % 16) * 16 + (b % 16)]")
    L("            end")
    L("        end")
    L("        return out")
    L("    end")
    L("    local " .. N.NAME_DECODED .. " = " .. N.NAME_RC4
        .. "(" .. N.NAME_KEY2 .. ", " .. N.NAME_ENC .. ")")
    L("    do")
    L("        local kl = #" .. N.NAME_KEY1 .. " local bx = " .. N.NAME_BXOR .. " local xt = " .. N.NAME_XTAB)
    L("        if bx then")
    L("            for i = 1, #" .. N.NAME_DECODED .. " do " .. N.NAME_DECODED .. "[i] = bx(" .. N.NAME_DECODED .. "[i], " .. N.NAME_KEY1 .. "[((i - 1) % kl) + 1]) end")
    L("        else")
    L("            for i = 1, #" .. N.NAME_DECODED .. " do local a=" .. N.NAME_DECODED .. "[i] local b=" .. N.NAME_KEY1 .. "[((i-1)%kl)+1] " .. N.NAME_DECODED .. "[i]=xt[(a-a%16)+(b-b%16)/16]*16+xt[(a%16)*16+(b%16)] end")
    L("        end")
    L("    end")

    L(dec_src)
    at_mod.emit_gate2(L, N, _gate_primes, _BASE_G)
    do
        local _gmk3    = math.random(1, 127) * 2 + 1
        local _gmk4    = math.random(1, 127) * 2 + 1
        local _gkv2    = mangle()
        local _bh_diff = mangle()
        L("    local " .. _bh_diff .. " = (" .. N.NAME_BLOBH .. " - " .. obf_num(blob_data.blob_hash) .. ") % " .. obf_num(256))
        L("    local " .. _gkv2 .. " = ((" .. N.NAME_G2 .. " - " .. obf_num(_BASE_G2) .. ") % " .. obf_num(256) .. ") + " .. _bh_diff)
        L("    local " .. N.NAME_OPX .. " = " .. obf_num(opx_seed) .. " + " .. _gkv2 .. "*" .. obf_num(_gmk3))
        L("    for i=1,#" .. N.NAME_MK .. " do " .. N.NAME_MK .. "[i]=(" .. N.NAME_MK .. "[i]+" .. _gkv2 .. "*" .. obf_num(_gmk4) .. ")%256 end")
    end
    L("    local " .. N.NAME_PROTO .. " = " .. N.NAME_DECODE
        .. "(" .. N.NAME_DECODED .. ", " .. N.NAME_TAGS
        .. ", " .. N.NAME_MK .. ", " .. N.NAME_OPX .. ")")
    L(vm_src)
    L("    local " .. N.NAME_ENV .. " = _ENV or (getfenv and (getfenv(1) or getfenv(0))) or _G")
    L("    local " .. N.NAME_ENV_PROXY .. " = setmetatable({},{[" .. DS("__index") .. "]=" .. N.NAME_ENV .. "})")
    L("    if " .. N.NAME_RAWGET .. " then")
    for _, fname in ipairs({
        "print", "warn", "error", "tostring", "tonumber", "pcall", "xpcall",
        "type", "typeof", "rawget", "rawequal", "getmetatable", "setmetatable",
        "select", "next", "pairs", "ipairs",
    }) do
        L("        do local k=" .. DS(fname) .. " local f=" .. N.NAME_RAWGET
          .. "(" .. N.NAME_ENV .. ",k) if f then " .. N.NAME_ENV_PROXY .. "[k]=f end end")
    end
    L("    end")
    L("    return " .. N.NAME_VM_FN .. "(" .. N.NAME_PROTO .. "," .. N.NAME_ENV_PROXY
        .. "," .. N.NAME_MK .. "," .. N.NAME_CHAR .. "," .. N.NAME_OPX .. ")")
    L("end)()")

    local raw = table.concat(out_lines, "\n")
    local minified = minifier_mod.minify(raw)
    local wm  = "-- Protected by Kiri 1.0.0 Beta"
    return wm .. "\n\n" .. minified .. "\n"
end

return M
