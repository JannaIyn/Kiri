
local M = {}

function M.new(level)
    local LUA_KEYWORDS = {
        ['and']=true,['break']=true,['do']=true,['else']=true,
        ['elseif']=true,['end']=true,['false']=true,['for']=true,
        ['function']=true,['goto']=true,['if']=true,['in']=true,
        ['local']=true,['nil']=true,['not']=true,['or']=true,
        ['repeat']=true,['return']=true,['then']=true,['true']=true,
        ['until']=true,['while']=true,
    }
    local INNER_LOCALS = {
        ['ok']=true,['hk']=true,['info']=true,['kl']=true,
        ['i']=true,['j']=true,['r']=true,['p']=true,['s']=true,
        ['out']=true,['key']=true,['data']=true,['jj']=true,
        ['k']=true,['ab']=true,['bb']=true,['mt']=true,['id']=true,
        ['m']=true,['n']=true,['t']=true,['c']=true,['v']=true,
        ['e']=true,['args']=true,
        ['a']=true,['b']=true,['d']=true,['f']=true,['h']=true,
        ['g']=true,['l']=true,['o']=true,['q']=true,['u']=true,
        ['w']=true,['x']=true,['y']=true,['z']=true,
        ['fn']=true,['op']=true,['st']=true,['it']=true,['pa']=true,
        ['f2']=true,['s2']=true,['c2']=true,['is']=true,['kb']=true,
        ['mk']=true,['sl']=true,
        ['a0']=true,['a1']=true,['a2']=true,['b0']=true,['b1']=true,['b2']=true,
        ['c0']=true,['c1']=true,['c2']=true,['np']=true,['nP']=true,
        ['tt']=true,['va']=true,['hdr']=true,['opx']=true,['code']=true,
        ['protos']=true,['salt']=true,['enc']=true,['stop']=true,['sign']=true,
        ['mul']=true,['esign']=true,['r1']=true,['r2']=true,['r3']=true,
        ['off']=true,['len']=true,['parse_num']=true,
        ['lo']=true,['hi']=true,['res']=true,['hb']=true,
    }

    local CHARS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    local function nth_name(n)
        local base = #CHARS
        local s = ""
        while n > 0 do
            n = n - 1
            local idx = (n % base) + 1
            s = CHARS:sub(idx, idx) .. s
            n = math.floor(n / base)
        end
        return s
    end

    local _pool   = {}
    local _gen_i  = 1
    local function _grow(target)
        while #_pool < target do
            local nm = nth_name(_gen_i)
            _gen_i = _gen_i + 1
            if not LUA_KEYWORDS[nm] and not INNER_LOCALS[nm] then
                _pool[#_pool+1] = nm
            end
        end
    end
    _grow(512)
    for k = #_pool, 2, -1 do
        local j = math.random(1, k)
        _pool[k], _pool[j] = _pool[j], _pool[k]
    end

    local _idx = 0
    local function mangle()
        _idx = _idx + 1
        if _idx > #_pool then _grow(_idx + 1) end
        return _pool[_idx]
    end

    local NAME_VM_FN     = mangle()
    local NAME_PROTO     = mangle()
    local NAME_DECODED   = mangle()
    local NAME_ENC       = mangle()
    local NAME_KEY1      = mangle()
    local NAME_KEY2      = mangle()
    local NAME_RC4       = mangle()
    local NAME_XOR       = mangle()
    local NAME_DECODE    = mangle()
    local NAME_DECPROTO  = mangle()
    local NAME_DECVAL    = mangle()
    local NAME_ENV       = mangle()
    local NAME_ENV_PROXY = mangle()
    local NAME_TAGS      = mangle()
    local NAME_MK        = mangle()
    local NAME_OPX       = mangle()
    local NAME_CHAR      = mangle()
    local NAME_G         = mangle()
    local NAME_G2        = mangle()
    local NAME_ANK1      = mangle()
    local NAME_ANK2      = mangle()
    local NAME_ISCFN     = mangle()
    local NAME_BLOB      = mangle()
    local NAME_STRBOB    = mangle()
    local NAME_NIB       = mangle()
    local NAME_KEY3      = (level >= 3) and mangle() or nil
    local NAME_DS        = mangle()
    local NAME_DOFF      = math.random(1, 251)
    local NAME_DSTEP     = math.random(1, 251)
    local NAME_NALPHA    = mangle()
    local NAME_NATAB     = mangle()
    local NAME_BXOR      = mangle()

    local NAME_PCALL  = mangle()
    local NAME_XPCALL = mangle()
    local NAME_ERROR  = mangle()
    local NAME_TOSTR  = mangle()
    local NAME_TONUM  = mangle()
    local NAME_RAND   = mangle()
    local NAME_TYPE   = mangle()
    local NAME_RAWGET = mangle()
    local NAME_STR    = mangle()
    local NAME_DBG    = mangle()
    local NAME_TBL    = mangle()
    local NAME_GENV   = mangle()
    local NAME_DUMP   = mangle()
    local NAME_BYTE   = mangle()
    local NAME_SUB    = mangle()
    local NAME_CHR2   = mangle()
    local NAME_TCAT   = mangle()
    local NAME_TUNP   = mangle()
    local NAME_GINFO  = mangle()
    local NAME_GHOOK  = mangle()
    local NAME_SETHK  = mangle()
    local NAME_GLOCAL = mangle()
    local NAME_GUPVAL = mangle()
    local NAME_DINFO  = mangle()
    local NAME_GRMT   = mangle()
    local NAME_TYPOF  = mangle()
    local NAME_SETMT  = mangle()
    local NAME_GETMT  = mangle()
    local NAME_GETFNV = mangle()
    local NAME_SETFNV = mangle()
    local NAME_ISCC   = mangle()
    local NAME_ISLC   = mangle()

    local NAME_UNPACK  = mangle()
    local NAME_SELECT  = mangle()
    local NAME_TYPET   = mangle()
    local NAME_NEXT    = mangle()
    local NAME_BOX     = mangle()
    local NAME_BTC     = mangle()
    local NAME_KFN     = mangle()
    local NAME_EXEC    = mangle()
    local NAME_PRT     = mangle()

    local _VN = {
        RET       = mangle(),
        RETN      = mangle(),
        DPT       = mangle(),
        ARGS      = mangle(),
        UPVALS    = mangle(),
        VARARGS   = mangle(),
        VINST     = mangle(),
        VOP       = mangle(),
        VH        = mangle(),
        CARGS     = mangle(),
        FNIDX     = mangle(),
        VRETS     = mangle(),
        NRETA     = mangle(),
        NACT      = mangle(),
        VNARGS    = mangle(),
        VNRETS    = mangle(),
        NARGS     = mangle(),
        VALOCAL   = mangle(),
        VCLOSURE  = mangle(),
        VPA       = mangle(),
        VUPV      = mangle(),
        VDESC     = mangle(),
        LI        = mangle(),
        LJ        = mangle(),
        LB        = mangle(),
        LK        = mangle(),
        LV        = mangle(),
        LT        = mangle(),
        LN        = mangle(),
        LA        = mangle(),
        LR        = mangle(),
        LP        = mangle(),
        LD        = mangle(),
        LM        = mangle(),
        LCACHED   = mangle(),
        LENC      = mangle(),
        LSALT     = mangle(),
        LSL       = mangle(),
        LMK       = mangle(),
        LMKL      = mangle(),
        LMKB      = mangle(),
        LSB       = mangle(),
        LDERV     = mangle(),
        LRTAB     = mangle(),
        LR1       = mangle(),
        LR2       = mangle(),
        LR3       = mangle(),
        LKL       = mangle(),
        LOUT      = mangle(),
        LIDX      = mangle(),
        LKB       = mangle(),
        LAB       = mangle(),
        LBB       = mangle(),
        LRESULT   = mangle(),
        LNUM      = mangle(),
        LBUF      = mangle(),
        LPARTS    = mangle(),
        LFN       = mangle(),
        LSTEP     = mangle(),
        LLIMIT    = mangle(),
        LINIT     = mangle(),
        LSLOT     = mangle(),
        LBASE     = mangle(),
        LNVARS    = mangle(),
        LOFFSET   = mangle(),
        LMT       = mangle(),
        LIT       = mangle(),
        LF2       = mangle(),
        LS2       = mangle(),
        LC2       = mangle(),
        LST       = mangle(),
        LCTRL     = mangle(),
        LRETS     = mangle(),
        LF        = mangle(),
        LKIND     = mangle(),
        LBASE_IDX = mangle(),
        LCONT     = mangle(),
        LB_GETLOC = mangle(),
        LB_SETLOC = mangle(),
        LV_JMPF   = mangle(),
        LV_JMPT   = mangle(),
        CURPC     = mangle(),
        WH        = mangle(),
    }

    local NAME_CODE    = mangle()
    local NAME_CONSTS  = mangle()
    local NAME_PROTOS  = mangle()
    local NAME_STK     = mangle()
    local NAME_MRK     = mangle()
    local NAME_LOC     = mangle()
    local NAME_SP      = mangle()
    local NAME_MP      = mangle()
    local NAME_PC      = mangle()
    local NAME_CODEN   = mangle()
    local NAME_FLD_E   = mangle()
    local NAME_FLD_S   = mangle()
    local NAME_FLD_N   = mangle()
    local NAME_FLD_R   = mangle()
    local NAME_FLD_NP  = mangle()
    local NAME_FLD_VA  = mangle()
    local NAME_FLD_K   = mangle()
    local NAME_FLD_P   = mangle()
    local NAME_FLD_C   = mangle()

    local _slot_perm = {1, 2, 3, 4}
    for _si = 4, 2, -1 do
        local _sj = math.random(1, _si)
        _slot_perm[_si], _slot_perm[_sj] = _slot_perm[_sj], _slot_perm[_si]
    end
    local SLOT_OP = _slot_perm[1]
    local SLOT_A  = _slot_perm[2]
    local SLOT_B  = _slot_perm[3]
    local SLOT_C  = _slot_perm[4]

    local NAME_INS_TMP = mangle()
    local NAME_RAW_TMP = mangle()
    local NAME_BX8     = mangle()
    local NAME_ROP     = mangle()
    local NAME_HCNT    = mangle()
    local NAME_KCACHE  = mangle()
    local NAME_TCONCAT = mangle()
    local NAME_POS     = mangle()
    local NAME_TN      = mangle()
    local NAME_TT      = mangle()
    local NAME_TF      = mangle()
    local NAME_TNUM    = mangle()
    local NAME_TSTR    = mangle()
    local NAME_TLIST   = mangle()
    local NAME_TPROTO  = mangle()
    local NAME_TCODE   = mangle()
    local NAME_TSTRX   = mangle()
    local NAME_LE4     = mangle()

    local GMN_OK     = mangle()
    local GMN_INFO   = mangle()
    local GMN_CV     = mangle()
    local GMN_C1     = mangle()
    local GMN_ID     = mangle()
    local GMN_ES     = mangle()
    local GMN_EM     = mangle()
    local GMN_C2     = mangle()
    local GMN_LN     = mangle()
    local GMN_CL     = mangle()
    local GMN_LD     = mangle()
    local GMN_N      = mangle()
    local GMN_HOK    = mangle()
    local GMN_HK     = mangle()
    local GMN_PROBE  = mangle()
    local GMN_DOK    = mangle()
    local GMN_WC     = mangle()
    local GMN_RBXOK  = mangle()
    local GMN_C6     = mangle()
    local GMN_MT     = mangle()
    local GMN_GP     = mangle()
    local GMN_C7     = mangle()
    local GMN_DIAGFN = mangle()
    local GMN_C8     = mangle()
    local GMN_C9     = mangle()
    local GMN_C10    = mangle()
    local GMN_C11    = mangle()
    local GMN_C12    = mangle()
    local GMN_C13    = mangle()
    local GMN_C14    = mangle()
    local GMN_C15    = mangle()
    local GMN_RSVC   = mangle()
    local GMN_HB     = mangle()
    local GMN_CONN   = mangle()
    local GMN_SRC    = mangle()
    local GMN_CHN    = mangle()
    local GMN_ENT    = mangle()
    local GMN_TYP    = mangle()
    local GMN_C16    = mangle()
    local GMN_C17    = mangle()
    local GMN_C18    = mangle()
    local GMN_C19    = mangle()
    local GMN_C20    = mangle()
    local GMN_GLOK   = mangle()
    local GMN_PMT    = mangle()
    local GMN_TOBJ   = mangle()
    local GMN_FENV1  = mangle()
    local GMN_FEMT   = mangle()
    local GMN_BP     = mangle()
    local GMN_BI     = mangle()
    local GMN_BV     = mangle()
    local GMN_V1     = mangle()
    local GMN_V2     = mangle()
    local GMN_V3     = mangle()
    local GMN_BT     = mangle()
    local GMN_LS     = mangle()

    local PRIME_POOL = {}
    do
        local seen = {}
        while #PRIME_POOL < 64 do
            local v = math.random(4001, 99999)
            if not seen[v] then seen[v] = true; PRIME_POOL[#PRIME_POOL+1] = v end
        end
    end

    local function obf_num(v)
        if v == 0 then
            local k = math.random(3)
            if k == 1 then return "(" .. NAME_ANK1 .. "-4)"
            elseif k == 2 then return "(" .. NAME_ANK2 .. "-7)"
            else return "(" .. NAME_ANK2 .. "-" .. NAME_ANK1 .. "-3)" end
        end
        local mode = math.random(6)
        if mode == 1 then
            local q = math.floor(v / 4)
            local r = v - q * 4
            local P = math.random(5, 137)
            return "((" .. (q + P) .. "-" .. P .. ")*" .. NAME_ANK1 .. "+" .. r .. ")"
        elseif mode == 2 then
            local q = math.floor(v / 7)
            local r = v - q * 7
            local P = math.random(5, 137)
            return "((" .. (q + P) .. "-" .. P .. ")*" .. NAME_ANK2 .. "+" .. r .. ")"
        elseif mode == 3 then
            local k = (math.random(2) == 1) and 11 or 28
            local ek = (k == 11) and ("(" .. NAME_ANK1 .. "+" .. NAME_ANK2 .. ")")
                                 or  ("(" .. NAME_ANK1 .. "*" .. NAME_ANK2 .. ")")
            local q = math.floor(v / k)
            local r = v - q * k
            local P = math.random(3, 97)
            return "((" .. (q + P) .. "-" .. P .. ")*" .. ek .. "+" .. r .. ")"
        elseif mode == 4 then
            local A = math.random(7, 200)
            local B = math.floor(v / A)
            local C = v - A * B
            if math.random(2) == 1 and A > C + 1 then
                return "(" .. A .. "*" .. (B + 1) .. "-" .. (A - C) .. "+(" .. NAME_ANK1 .. "-4))"
            else
                return "(" .. A .. "*" .. B .. "+" .. C .. "+(" .. NAME_ANK2 .. "-7))"
            end
        elseif mode == 5 then
            local P = math.random(3, 131)
            return "((function()return " .. (v + P + 4) .. " end)()-" .. NAME_ANK1 .. "-" .. P .. ")"
        else
            local F = math.random(2, 6); local P = math.random(3, 97)
            return "(((" .. (v * F + P + 7) .. ")-" .. NAME_ANK2 .. "-" .. P .. ")/" .. F .. ")"
        end
    end

    local function loader_opaque_true()
        local A = math.random(1, 999); local B = math.random(2, 100)
        local form = math.random(4)
        if form == 1 then return obf_num(A * A + 1) .. ">" .. obf_num(0)
        elseif form == 2 then return obf_num(A * A) .. ">=" .. obf_num(0)
        elseif form == 3 then return obf_num(A) .. "+" .. obf_num(A) .. "==" .. obf_num(2 * A)
        else return obf_num(A % B) .. "<" .. obf_num(B) end
    end

    local function loader_opaque_false()
        local A = math.random(1, 999); local form = math.random(4)
        if form == 1 then return obf_num(A * A + 1) .. "<" .. obf_num(0)
        elseif form == 2 then return obf_num(A) .. "~=" .. obf_num(A)
        elseif form == 3 then return obf_num(A) .. ">" .. obf_num(A + 1)
        else return obf_num(A + 1) .. "<=" .. obf_num(A) end
    end

    local _s1 = math.random(65, 90)
    local _s2 = math.random(97, 122)
    local SENTINEL_PFX_EXPR = NAME_CHR2 .. "(" .. obf_num(_s1) .. ").." .. NAME_CHR2 .. "(" .. obf_num(_s2) .. ")"

    local _prime_idx = 0
    local function nextP()
        _prime_idx = _prime_idx + 1
        return obf_num(PRIME_POOL[_prime_idx])
    end
    local function nextP_value()
        _prime_idx = _prime_idx + 1
        return PRIME_POOL[_prime_idx]
    end

    local _NA_POOL = {}
    for c = 33, 126 do
        if c ~= 34 and c ~= 44 and c ~= 59 and c ~= 92 then
            _NA_POOL[#_NA_POOL+1] = string.char(c)
        end
    end
    for k = #_NA_POOL, 2, -1 do
        local j = math.random(1, k); _NA_POOL[k], _NA_POOL[j] = _NA_POOL[j], _NA_POOL[k]
    end
    local _NA_CHARS = {}
    local _NA_MAP   = {}
    for i = 1, 64 do
        _NA_CHARS[i] = _NA_POOL[i]
        _NA_MAP[_NA_POOL[i]] = i - 1
    end
    local _NA_STR = table.concat(_NA_CHARS)

    local function enc_name(s)
        local n = #s
        assert(n < 64, "enc_name: string too long")
        local bytes = {}
        for i2 = 1, n do bytes[i2] = (s:byte(i2) + NAME_DOFF + i2 * NAME_DSTEP) % 256 end
        while #bytes % 3 ~= 0 do bytes[#bytes+1] = math.random(0, 255) end
        local chars = { _NA_CHARS[n + 1] }
        for i2 = 1, #bytes, 3 do
            local b0, b1, b2 = bytes[i2], bytes[i2+1], bytes[i2+2]
            local v0 = math.floor(b0 / 4)
            local v1 = (b0 % 4) * 16 + math.floor(b1 / 16)
            local v2 = (b1 % 16) * 4  + math.floor(b2 / 64)
            local v3 = b2 % 64
            chars[#chars+1] = _NA_CHARS[v0+1]
            chars[#chars+1] = _NA_CHARS[v1+1]
            chars[#chars+1] = _NA_CHARS[v2+1]
            chars[#chars+1] = _NA_CHARS[v3+1]
        end
        return '"' .. table.concat(chars) .. '"'
    end

    local function DS(s)
        return NAME_DS .. "(" .. enc_name(s) .. ")"
    end

    return {
        mangle               = mangle,
        obf_num              = obf_num,
        loader_opaque_true   = loader_opaque_true,
        loader_opaque_false  = loader_opaque_false,
        enc_name             = enc_name,
        DS                   = DS,
        nextP                = nextP,
        nextP_value          = nextP_value,
        NAME_DOFF            = NAME_DOFF,
        NAME_DSTEP           = NAME_DSTEP,
        _NA_STR              = _NA_STR,
        _NA_CHARS            = _NA_CHARS,
        SENTINEL_PFX_EXPR    = SENTINEL_PFX_EXPR,
        SLOT_OP              = SLOT_OP,
        SLOT_A               = SLOT_A,
        SLOT_B               = SLOT_B,
        SLOT_C               = SLOT_C,
        _VN                  = _VN,
        NAME_VM_FN           = NAME_VM_FN,
        NAME_PROTO           = NAME_PROTO,
        NAME_DECODED         = NAME_DECODED,
        NAME_ENC             = NAME_ENC,
        NAME_KEY1            = NAME_KEY1,
        NAME_KEY2            = NAME_KEY2,
        NAME_RC4             = NAME_RC4,
        NAME_XOR             = NAME_XOR,
        NAME_DECODE          = NAME_DECODE,
        NAME_DECPROTO        = NAME_DECPROTO,
        NAME_DECVAL          = NAME_DECVAL,
        NAME_ENV             = NAME_ENV,
        NAME_ENV_PROXY       = NAME_ENV_PROXY,
        NAME_TAGS            = NAME_TAGS,
        NAME_MK              = NAME_MK,
        NAME_OPX             = NAME_OPX,
        NAME_CHAR            = NAME_CHAR,
        NAME_G               = NAME_G,
        NAME_G2              = NAME_G2,
        NAME_ANK1            = NAME_ANK1,
        NAME_ANK2            = NAME_ANK2,
        NAME_ISCFN           = NAME_ISCFN,
        NAME_BLOB            = NAME_BLOB,
        NAME_STRBOB          = NAME_STRBOB,
        NAME_NIB             = NAME_NIB,
        NAME_KEY3            = NAME_KEY3,
        NAME_DS              = NAME_DS,
        NAME_NALPHA          = NAME_NALPHA,
        NAME_NATAB           = NAME_NATAB,
        NAME_BXOR            = NAME_BXOR,
        NAME_PCALL           = NAME_PCALL,
        NAME_XPCALL          = NAME_XPCALL,
        NAME_ERROR           = NAME_ERROR,
        NAME_TOSTR           = NAME_TOSTR,
        NAME_TONUM           = NAME_TONUM,
        NAME_RAND            = NAME_RAND,
        NAME_TYPE            = NAME_TYPE,
        NAME_RAWGET          = NAME_RAWGET,
        NAME_STR             = NAME_STR,
        NAME_DBG             = NAME_DBG,
        NAME_TBL             = NAME_TBL,
        NAME_GENV            = NAME_GENV,
        NAME_DUMP            = NAME_DUMP,
        NAME_BYTE            = NAME_BYTE,
        NAME_SUB             = NAME_SUB,
        NAME_CHR2            = NAME_CHR2,
        NAME_TCAT            = NAME_TCAT,
        NAME_TUNP            = NAME_TUNP,
        NAME_GINFO           = NAME_GINFO,
        NAME_GHOOK           = NAME_GHOOK,
        NAME_SETHK           = NAME_SETHK,
        NAME_GLOCAL          = NAME_GLOCAL,
        NAME_GUPVAL          = NAME_GUPVAL,
        NAME_DINFO           = NAME_DINFO,
        NAME_GRMT            = NAME_GRMT,
        NAME_TYPOF           = NAME_TYPOF,
        NAME_SETMT           = NAME_SETMT,
        NAME_GETMT           = NAME_GETMT,
        NAME_GETFNV          = NAME_GETFNV,
        NAME_SETFNV          = NAME_SETFNV,
        NAME_ISCC            = NAME_ISCC,
        NAME_ISLC            = NAME_ISLC,
        NAME_UNPACK          = NAME_UNPACK,
        NAME_SELECT          = NAME_SELECT,
        NAME_TYPET           = NAME_TYPET,
        NAME_NEXT            = NAME_NEXT,
        NAME_BOX             = NAME_BOX,
        NAME_BTC             = NAME_BTC,
        NAME_KFN             = NAME_KFN,
        NAME_EXEC            = NAME_EXEC,
        NAME_PRT             = NAME_PRT,
        NAME_CODE            = NAME_CODE,
        NAME_CONSTS          = NAME_CONSTS,
        NAME_PROTOS          = NAME_PROTOS,
        NAME_STK             = NAME_STK,
        NAME_MRK             = NAME_MRK,
        NAME_LOC             = NAME_LOC,
        NAME_SP              = NAME_SP,
        NAME_MP              = NAME_MP,
        NAME_PC              = NAME_PC,
        NAME_CODEN           = NAME_CODEN,
        NAME_FLD_E           = NAME_FLD_E,
        NAME_FLD_S           = NAME_FLD_S,
        NAME_FLD_N           = NAME_FLD_N,
        NAME_FLD_R           = NAME_FLD_R,
        NAME_FLD_NP          = NAME_FLD_NP,
        NAME_FLD_VA          = NAME_FLD_VA,
        NAME_FLD_K           = NAME_FLD_K,
        NAME_FLD_P           = NAME_FLD_P,
        NAME_FLD_C           = NAME_FLD_C,
        NAME_INS_TMP         = NAME_INS_TMP,
        NAME_RAW_TMP         = NAME_RAW_TMP,
        NAME_BX8             = NAME_BX8,
        NAME_ROP             = NAME_ROP,
        NAME_HCNT            = NAME_HCNT,
        NAME_KCACHE          = NAME_KCACHE,
        NAME_TCONCAT         = NAME_TCONCAT,
        NAME_POS             = NAME_POS,
        NAME_TN              = NAME_TN,
        NAME_TT              = NAME_TT,
        NAME_TF              = NAME_TF,
        NAME_TNUM            = NAME_TNUM,
        NAME_TSTR            = NAME_TSTR,
        NAME_TLIST           = NAME_TLIST,
        NAME_TPROTO          = NAME_TPROTO,
        NAME_TCODE           = NAME_TCODE,
        NAME_TSTRX           = NAME_TSTRX,
        NAME_LE4             = NAME_LE4,
        GMN_OK               = GMN_OK,
        GMN_INFO             = GMN_INFO,
        GMN_CV               = GMN_CV,
        GMN_C1               = GMN_C1,
        GMN_ID               = GMN_ID,
        GMN_ES               = GMN_ES,
        GMN_EM               = GMN_EM,
        GMN_C2               = GMN_C2,
        GMN_LN               = GMN_LN,
        GMN_CL               = GMN_CL,
        GMN_LD               = GMN_LD,
        GMN_N                = GMN_N,
        GMN_HOK              = GMN_HOK,
        GMN_HK               = GMN_HK,
        GMN_PROBE            = GMN_PROBE,
        GMN_DOK              = GMN_DOK,
        GMN_WC               = GMN_WC,
        GMN_RBXOK            = GMN_RBXOK,
        GMN_C6               = GMN_C6,
        GMN_MT               = GMN_MT,
        GMN_GP               = GMN_GP,
        GMN_C7               = GMN_C7,
        GMN_DIAGFN           = GMN_DIAGFN,
        GMN_C8               = GMN_C8,
        GMN_C9               = GMN_C9,
        GMN_C10              = GMN_C10,
        GMN_C11              = GMN_C11,
        GMN_C12              = GMN_C12,
        GMN_C13              = GMN_C13,
        GMN_C14              = GMN_C14,
        GMN_C15              = GMN_C15,
        GMN_RSVC             = GMN_RSVC,
        GMN_HB               = GMN_HB,
        GMN_CONN             = GMN_CONN,
        GMN_SRC              = GMN_SRC,
        GMN_CHN              = GMN_CHN,
        GMN_ENT              = GMN_ENT,
        GMN_TYP              = GMN_TYP,
        GMN_C16              = GMN_C16,
        GMN_C17              = GMN_C17,
        GMN_C18              = GMN_C18,
        GMN_C19              = GMN_C19,
        GMN_C20              = GMN_C20,
        GMN_GLOK             = GMN_GLOK,
        GMN_PMT              = GMN_PMT,
        GMN_TOBJ             = GMN_TOBJ,
        GMN_FENV1            = GMN_FENV1,
        GMN_FEMT             = GMN_FEMT,
        GMN_BP               = GMN_BP,
        GMN_BI               = GMN_BI,
        GMN_BV               = GMN_BV,
        GMN_V1               = GMN_V1,
        GMN_V2               = GMN_V2,
        GMN_V3               = GMN_V3,
        GMN_BT               = GMN_BT,
        GMN_LS               = GMN_LS,
    }
end

return M
