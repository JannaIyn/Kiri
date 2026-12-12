
local M = {}

function M.patch(vm_src, dec_src, N, opc_pool, dec_cfg, decoy_opcs)
    local mangle = N.mangle
    dec_cfg = dec_cfg or {}

    -- Fast zero-closure arithmetic obfuscation for hot-path VM constants
    local function obf_const(v)
        if v == 0 then return "0" end
        local mode = math.random(4)
        if mode == 1 then
            local A = math.random(7, 199)
            local B = math.floor(v / A)
            local C = v - A * B
            if math.random(2) == 1 and A > C + 1 then
                return "(" .. A .. "*" .. (B + 1) .. "-" .. (A - C) .. ")"
            else
                return "(" .. A .. "*" .. B .. "+" .. C .. ")"
            end
        elseif mode == 2 then
            local P = math.random(3, 197)
            return "((" .. (v + P) .. ")-" .. P .. ")"
        elseif mode == 3 then
            local P1 = math.random(3, 97)
            local P2 = math.random(3, 97)
            return "((" .. (v + P1 + P2) .. ")-(" .. (P1 + P2) .. "))"
        else
            local F = math.random(2, 6)
            local P = math.random(3, 97)
            return "(((" .. (v * F + P) .. ")-" .. P .. ")/" .. F .. ")"
        end
    end

    -- Per-build dynamic opcode scramble parameters
    local M_S   = math.random(13, 97)
    local M_OFF = math.random(17, 791)
    local M_MOD = 257 * M_S + M_OFF + math.random(19, 899)
    local M_K1  = math.random(5, 251)
    local M_K2  = math.random(5, 251)
    local M_K3  = math.random(5, 251)
    local M_K4  = math.random(5, 251)
    local M_K5  = math.random(5, 251)
    local M_KA  = math.random(3, 127)
    local M_KC  = math.random(3, 127)
    local M_K0  = math.random(1, 500)
    local M_MK1 = math.random(1, 16)
    local M_MK2 = math.random(1, 16)

    local function build_mask_expr(idx_v, len_v, ins_v)
        local terms = {
            idx_v .. "*" .. obf_const(M_K1),
            len_v .. "*" .. obf_const(M_K2),
            "__opx__*" .. obf_const(M_K3),
            "__mk__[" .. obf_const(M_MK1) .. "]*" .. obf_const(M_K4),
            "__mk__[" .. obf_const(M_MK2) .. "]*" .. obf_const(M_K5),
            ins_v .. "[__slot_a__]*" .. obf_const(M_KA),
            ins_v .. "[__slot_c__]*" .. obf_const(M_KC),
            obf_const(M_K0),
        }
        for k = #terms, 2, -1 do
            local j = math.random(1, k)
            terms[k], terms[j] = terms[j], terms[k]
        end
        return "((" .. table.concat(terms, "+") .. ")%" .. obf_const(M_MOD) .. ")"
    end

    local dec_mask = build_mask_expr("i", "n", "__ins__")
    local vm_mask  = build_mask_expr("__cur_pc__", "__coden__", "__ins_v__")

    local scramble_expr = "((__rop__*" .. obf_const(M_S) .. "+" .. obf_const(M_OFF) .. "+" .. dec_mask .. ")%" .. obf_const(M_MOD) .. ")"
    local unmask_expr   = "((__ins_v__[__slot_op__]-" .. vm_mask .. ")%" .. obf_const(M_MOD) .. ")"

    dec_src = dec_src:gsub("__SCRAMBLE_OP__", function() return scramble_expr end)
    vm_src  = vm_src:gsub("__UNMASK_OP__",    function() return unmask_expr end)

    vm_src = vm_src:gsub("__vm__",     N.NAME_VM_FN)
    vm_src = vm_src:gsub("__env__",    N.NAME_ENV)
    vm_src = vm_src:gsub("__main__",   N.NAME_PROTO)
    vm_src = vm_src:gsub("__mk__",     N.NAME_MK)
    vm_src = vm_src:gsub("__opx__",    N.NAME_OPX)
    vm_src = vm_src:gsub("__CHAR__",   N.NAME_CHAR)
    vm_src = vm_src:gsub("__unpack__", N.NAME_UNPACK)
    vm_src = vm_src:gsub("__select__", N.NAME_SELECT)
    vm_src = vm_src:gsub("__pack__",   N.NAME_PACK)
    vm_src = vm_src:gsub("__typet__",  N.NAME_TYPET)
    vm_src = vm_src:gsub("__next__",   N.NAME_NEXT)
    vm_src = vm_src:gsub("__getmt__",  N.NAME_GETMT)
    vm_src = vm_src:gsub("__box__",    N.NAME_BOX)
    vm_src = vm_src:gsub("__btc__",    N.NAME_BTC)
    vm_src = vm_src:gsub("__K__",      N.NAME_KFN)
    vm_src = vm_src:gsub("__exec__",   N.NAME_EXEC)
    vm_src = vm_src:gsub("__prt__",    N.NAME_PRT)
    vm_src = vm_src:gsub("__code__",   N.NAME_CODE)
    vm_src = vm_src:gsub("__consts__", N.NAME_CONSTS)
    vm_src = vm_src:gsub("__protos__", N.NAME_PROTOS)
    vm_src = vm_src:gsub("__stk__",    N.NAME_STK)
    vm_src = vm_src:gsub("__mrk__",    N.NAME_MRK)
    vm_src = vm_src:gsub("__loc__",    N.NAME_LOC)
    vm_src = vm_src:gsub("__sp__",     N.NAME_SP)
    vm_src = vm_src:gsub("__mp__",     N.NAME_MP)
    vm_src = vm_src:gsub("__pc__",     N.NAME_PC)
    vm_src = vm_src:gsub("__coden__",  N.NAME_CODEN)
    vm_src = vm_src:gsub("__fld_e__",  N.NAME_FLD_E)
    vm_src = vm_src:gsub("__fld_s__",  N.NAME_FLD_S)
    vm_src = vm_src:gsub("__fld_n__",  N.NAME_FLD_N)
    vm_src = vm_src:gsub("__fld_r__",  N.NAME_FLD_R)
    vm_src = vm_src:gsub("__fld_np__", N.NAME_FLD_NP)
    vm_src = vm_src:gsub("__fld_va__", N.NAME_FLD_VA)
    vm_src = vm_src:gsub("__fld_k__",  N.NAME_FLD_K)
    vm_src = vm_src:gsub("__fld_p__",  N.NAME_FLD_P)
    vm_src = vm_src:gsub("__fld_c__",  N.NAME_FLD_C)
    vm_src = vm_src:gsub("__slot_op__", tostring(N.SLOT_OP))
    vm_src = vm_src:gsub("__slot_a__",  tostring(N.SLOT_A))
    vm_src = vm_src:gsub("__slot_b__",  tostring(N.SLOT_B))
    vm_src = vm_src:gsub("__slot_c__",  tostring(N.SLOT_C))
    vm_src = vm_src:gsub("__kcache__", N.NAME_KCACHE)
    vm_src = vm_src:gsub("__tc__",     N.NAME_TCONCAT)
    vm_src = vm_src:gsub("__bxor__",   N.NAME_BXOR)
    vm_src = vm_src:gsub("__xtab__",   N.NAME_XTAB)
    vm_src = vm_src:gsub("__err__",    N.NAME_ERROR)

    local VN = N._VN
    vm_src = vm_src:gsub("__ret_n__",   VN.RETN)
    vm_src = vm_src:gsub("__ret__",     VN.RET)
    vm_src = vm_src:gsub("__upvals__",  VN.UPVALS)
    vm_src = vm_src:gsub("__varargs__", VN.VARARGS)
    vm_src = vm_src:gsub("__args__",    VN.ARGS)
    vm_src = vm_src:gsub("__ins_v__",   VN.VINST)
    vm_src = vm_src:gsub("__cur_pc__",  VN.CURPC)
    vm_src = vm_src:gsub("__op_v__",    VN.VOP)
    vm_src = vm_src:gsub("__nrets_a__", VN.NRETA)
    vm_src = vm_src:gsub("__nact__",    VN.NACT)
    vm_src = vm_src:gsub("__fn_idx__",  VN.FNIDX)
    vm_src = vm_src:gsub("__cargs__",   VN.CARGS)
    vm_src = vm_src:gsub("__vrets__",   VN.VRETS)
    vm_src = vm_src:gsub("__nargs__",   VN.VNARGS)
    vm_src = vm_src:gsub("__nrets__",   VN.VNRETS)
    vm_src = vm_src:gsub("__va_loc__",  VN.VALOCAL)
    vm_src = vm_src:gsub("__n_args__",  VN.NARGS)
    vm_src = vm_src:gsub("__closure__", VN.VCLOSURE)
    vm_src = vm_src:gsub("__vupv__",    VN.VUPV)
    vm_src = vm_src:gsub("__vpa__",     VN.VPA)
    vm_src = vm_src:gsub("__desc__",    VN.VDESC)

    vm_src = vm_src:gsub("__lbase_idx__", VN.LBASE_IDX)
    vm_src = vm_src:gsub("__lb_getloc__", VN.LB_GETLOC)
    vm_src = vm_src:gsub("__lb_setloc__", VN.LB_SETLOC)
    vm_src = vm_src:gsub("__lv_jmpf__",   VN.LV_JMPF)
    vm_src = vm_src:gsub("__lv_jmpt__",   VN.LV_JMPT)

    do
        local function make_styles(n, max_s)
            local res = {}
            for ii = 1, n do
                local s
                repeat s = math.random(max_s) until #res == 0 or s ~= res[#res]
                res[ii] = s
            end
            return res
        end
        local arith_styles = make_styles(6, 4)
        local cmp_styles   = make_styles(6, 4)
        local ai, ci = 0, 0

        local function gen_arith(op)
            ai = ai + 1
            local s = arith_styles[ai]
            local S, P = N.NAME_STK, N.NAME_SP
            if s == 1 then
                local r = mangle()
                return ("local %s=%s[%s];%s[%s]=nil;%s=%s-1;%s[%s]=%s[%s]%s%s")
                    :format(r,S,P, S,P, P,P, S,P,S,P,op,r)
            elseif s == 2 then
                local l, r = mangle(), mangle()
                return ("local %s,%s=%s[%s-1],%s[%s];%s[%s]=nil;%s=%s-1;%s[%s]=%s%s%s")
                    :format(l,r,S,P,S,P, S,P, P,P, S,P,l,op,r)
            elseif s == 3 then
                return ("%s[%s-1]=%s[%s-1]%s%s[%s];%s[%s]=nil;%s=%s-1")
                    :format(S,P, S,P,op,S,P, S,P, P,P)
            else
                local r = mangle()
                return ("local %s=%s[%s];%s=%s-1;%s[%s]=%s[%s]%s%s;%s[%s+1]=nil")
                    :format(r,S,P, P,P, S,P,S,P,op,r, S,P)
            end
        end

        local function gen_cmp(op)
            ci = ci + 1
            local s = cmp_styles[ci]
            local S, P = N.NAME_STK, N.NAME_SP
            if s == 1 then
                local r = mangle()
                return ("local %s=%s[%s];%s[%s]=nil;%s=%s-1;%s[%s]=(%s[%s]%s%s)")
                    :format(r,S,P, S,P, P,P, S,P,S,P,op,r)
            elseif s == 2 then
                local l, r = mangle(), mangle()
                return ("local %s,%s=%s[%s-1],%s[%s];%s[%s]=nil;%s=%s-1;%s[%s]=%s%s%s")
                    :format(l,r,S,P,S,P, S,P, P,P, S,P,l,op,r)
            elseif s == 3 then
                local res = mangle()
                return ("local %s=%s[%s-1]%s%s[%s];%s[%s]=nil;%s=%s-1;%s[%s]=%s")
                    :format(res,S,P,op,S,P, S,P, P,P, S,P,res)
            else
                local r = mangle()
                return ("local %s=%s[%s];%s=%s-1;%s[%s]=(%s[%s]%s%s);%s[%s+1]=nil")
                    :format(r,S,P, P,P, S,P,S,P,op,r, S,P)
            end
        end

        vm_src = vm_src:gsub("__BODY_ADD__", function() return gen_arith("+")  end)
        vm_src = vm_src:gsub("__BODY_SUB__", function() return gen_arith("-")  end)
        vm_src = vm_src:gsub("__BODY_MUL__", function() return gen_arith("*")  end)
        vm_src = vm_src:gsub("__BODY_DIV__", function() return gen_arith("/")  end)
        vm_src = vm_src:gsub("__BODY_MOD__", function() return gen_arith("%")  end)
        vm_src = vm_src:gsub("__BODY_POW__", function() return gen_arith("^")  end)
        vm_src = vm_src:gsub("__BODY_EQ__",  function() return gen_cmp("==")   end)
        vm_src = vm_src:gsub("__BODY_NEQ__", function() return gen_cmp("~=")   end)
        vm_src = vm_src:gsub("__BODY_LT__",  function() return gen_cmp("<")    end)
        vm_src = vm_src:gsub("__BODY_LE__",  function() return gen_cmp("<=")   end)
        vm_src = vm_src:gsub("__BODY_GT__",  function() return gen_cmp(">")    end)
        vm_src = vm_src:gsub("__BODY_GE__",  function() return gen_cmp(">=")   end)
    end

    vm_src = vm_src:gsub("__lcached__",   VN.LCACHED)
    vm_src = vm_src:gsub("__lresult__",   VN.LRESULT)
    vm_src = vm_src:gsub("__lnum__",      VN.LNUM)
    vm_src = vm_src:gsub("__loffset__",   VN.LOFFSET)
    vm_src = vm_src:gsub("__llimit__",    VN.LLIMIT)
    vm_src = vm_src:gsub("__lnvars__",    VN.LNVARS)
    vm_src = vm_src:gsub("__lparts__",    VN.LPARTS)
    vm_src = vm_src:gsub("__lctrl__",     VN.LCTRL)
    vm_src = vm_src:gsub("__lrets__",     VN.LRETS)
    vm_src = vm_src:gsub("__linit__",     VN.LINIT)
    vm_src = vm_src:gsub("__lslot__",     VN.LSLOT)
    vm_src = vm_src:gsub("__lbase__",     VN.LBASE)
    vm_src = vm_src:gsub("__lkind__",     VN.LKIND)
    vm_src = vm_src:gsub("__lstep__",     VN.LSTEP)
    vm_src = vm_src:gsub("__lcont__",     VN.LCONT)
    vm_src = vm_src:gsub("__lmkl__",      VN.LMKL)
    vm_src = vm_src:gsub("__lmkb__",      VN.LMKB)
    vm_src = vm_src:gsub("__lsalt__",     VN.LSALT)
    vm_src = vm_src:gsub("__lsb__",       VN.LSB)
    vm_src = vm_src:gsub("__lderv__",     VN.LDERV)
    vm_src = vm_src:gsub("__lR__",        VN.LRTAB)
    vm_src = vm_src:gsub("__lr1__",       VN.LR1)
    vm_src = vm_src:gsub("__lr2__",       VN.LR2)
    vm_src = vm_src:gsub("__lr3__",       VN.LR3)
    vm_src = vm_src:gsub("__lenc__",      VN.LENC)
    vm_src = vm_src:gsub("__lout__",      VN.LOUT)
    vm_src = vm_src:gsub("__lbuf__",      VN.LBUF)
    vm_src = vm_src:gsub("__lidx__",      VN.LIDX)
    vm_src = vm_src:gsub("__lkb__",       VN.LKB)
    vm_src = vm_src:gsub("__lab__",       VN.LAB)
    vm_src = vm_src:gsub("__lbb__",       VN.LBB)
    vm_src = vm_src:gsub("__lfn__",       VN.LFN)
    vm_src = vm_src:gsub("__lmk__",       VN.LMK)
    vm_src = vm_src:gsub("__lkl__",       VN.LKL)
    vm_src = vm_src:gsub("__lsl__",       VN.LSL)
    vm_src = vm_src:gsub("__lf2__",       VN.LF2)
    vm_src = vm_src:gsub("__ls2__",       VN.LS2)
    vm_src = vm_src:gsub("__lc2__",       VN.LC2)
    vm_src = vm_src:gsub("__lst__",       VN.LST)
    vm_src = vm_src:gsub("__lmt__",       VN.LMT)
    vm_src = vm_src:gsub("__lit__",       VN.LIT)
    vm_src = vm_src:gsub("__lf__",        VN.LF)
    vm_src = vm_src:gsub("__la__",        VN.LA)
    vm_src = vm_src:gsub("__lb__",        VN.LB)
    vm_src = vm_src:gsub("__lk__",        VN.LK)
    vm_src = vm_src:gsub("__lv__",        VN.LV)
    vm_src = vm_src:gsub("__lt__",        VN.LT)
    vm_src = vm_src:gsub("__ln__",        VN.LN)
    vm_src = vm_src:gsub("__lr__",        VN.LR)
    vm_src = vm_src:gsub("__lp__",        VN.LP)
    vm_src = vm_src:gsub("__ld__",        VN.LD)
    vm_src = vm_src:gsub("__lm__",        VN.LM)
    vm_src = vm_src:gsub("__lj__",        VN.LJ)
    vm_src = vm_src:gsub("__li__",        VN.LI)
    vm_src = vm_src:gsub("__lprev__",     VN.LPREV)
    vm_src = vm_src:gsub("__leb__",       VN.LEB)

    dec_src = dec_src:gsub("__decode__",    N.NAME_DECODE)
    dec_src = dec_src:gsub("__dec_proto__", N.NAME_DECPROTO)
    dec_src = dec_src:gsub("__dec_val__",   N.NAME_DECVAL)
    dec_src = dec_src:gsub("__tags__",      N.NAME_TAGS)
    dec_src = dec_src:gsub("__mk__",        N.NAME_MK)
    dec_src = dec_src:gsub("__opx__",       N.NAME_OPX)
    dec_src = dec_src:gsub("__b__",         N.NAME_DECODED)
    dec_src = dec_src:gsub("__pos__",       N.NAME_POS)
    dec_src = dec_src:gsub("__tn__",        N.NAME_TN)
    dec_src = dec_src:gsub("__tt__",        N.NAME_TT)
    dec_src = dec_src:gsub("__tf__",        N.NAME_TF)
    dec_src = dec_src:gsub("__tnum__",      N.NAME_TNUM)
    dec_src = dec_src:gsub("__tstr__",      N.NAME_TSTR)
    dec_src = dec_src:gsub("__tlist__",     N.NAME_TLIST)
    dec_src = dec_src:gsub("__tproto__",    N.NAME_TPROTO)
    dec_src = dec_src:gsub("__le4__",       N.NAME_LE4)
    dec_src = dec_src:gsub("__fld_e__",     N.NAME_FLD_E)
    dec_src = dec_src:gsub("__fld_s__",     N.NAME_FLD_S)
    dec_src = dec_src:gsub("__fld_n__",     N.NAME_FLD_N)
    dec_src = dec_src:gsub("__fld_r__",     N.NAME_FLD_R)
    dec_src = dec_src:gsub("__tstrx__",     N.NAME_TSTRX)
    dec_src = dec_src:gsub("__tnumx__",     N.NAME_TNUMX)
    dec_src = dec_src:gsub("__tcode__",     N.NAME_TCODE)
    dec_src = dec_src:gsub("__DEC_BIAS__",  function() return obf_const(dec_cfg.bias or 8388608) end)
    dec_src = dec_src:gsub("__DEC_MA1__",   function() return obf_const(dec_cfg.ma1  or 131) end)
    dec_src = dec_src:gsub("__DEC_MA2__",   function() return obf_const(dec_cfg.ma2  or 17)  end)
    dec_src = dec_src:gsub("__DEC_MA3__",   function() return obf_const(dec_cfg.ma3  or 5)   end)
    dec_src = dec_src:gsub("__DEC_MB1__",   function() return obf_const(dec_cfg.mb1  or 73)  end)
    dec_src = dec_src:gsub("__DEC_MB2__",   function() return obf_const(dec_cfg.mb2  or 29)  end)
    dec_src = dec_src:gsub("__DEC_MB3__",   function() return obf_const(dec_cfg.mb3  or 11)  end)
    dec_src = dec_src:gsub("__DEC_MC1__",   function() return obf_const(dec_cfg.mc1  or 37)  end)
    dec_src = dec_src:gsub("__DEC_MC2__",   function() return obf_const(dec_cfg.mc2  or 43)  end)
    dec_src = dec_src:gsub("__DEC_MC3__",   function() return obf_const(dec_cfg.mc3  or 7)   end)
    dec_src = dec_src:gsub("__fld_np__",    N.NAME_FLD_NP)
    dec_src = dec_src:gsub("__fld_va__",    N.NAME_FLD_VA)
    dec_src = dec_src:gsub("__fld_k__",     N.NAME_FLD_K)
    dec_src = dec_src:gsub("__fld_p__",     N.NAME_FLD_P)
    dec_src = dec_src:gsub("__fld_c__",     N.NAME_FLD_C)
    dec_src = dec_src:gsub("__slot_op__",   tostring(N.SLOT_OP))
    dec_src = dec_src:gsub("__slot_a__",    tostring(N.SLOT_A))
    dec_src = dec_src:gsub("__slot_b__",    tostring(N.SLOT_B))
    dec_src = dec_src:gsub("__slot_c__",    tostring(N.SLOT_C))
    dec_src = dec_src:gsub("__ins__",       N.NAME_INS_TMP)
    dec_src = dec_src:gsub("__raw__",       N.NAME_RAW_TMP)
    dec_src = dec_src:gsub("__bx8__",       N.NAME_BX8)
    dec_src = dec_src:gsub("__bxor__",      N.NAME_BXOR)
    dec_src = dec_src:gsub("__xtab__",      N.NAME_XTAB)
    dec_src = dec_src:gsub("__rop__",       N.NAME_ROP)
    dec_src = dec_src:gsub("__wh__",        VN.WH)

    -- ----------------------------------------------------------------
    -- Polymorphic inline binary-search dispatch tree (eliminates __dpt__)
    -- ----------------------------------------------------------------
    do
        local VOP_NAME = VN.VOP
        local ERR_NAME = N.NAME_ERROR

        local lines = {}
        for line in (vm_src .. "\n"):gmatch("([^\n]*)\n") do
            lines[#lines + 1] = line
        end

        local h_start_pat = "^        __dpt__%[(%d+)%] = function"
        local handlers = {}
        for i, line in ipairs(lines) do
            local idx_str = line:match(h_start_pat)
            if idx_str then
                local op_idx = tonumber(idx_str)
                handlers[#handlers + 1] = {
                    start_line = i,
                    op_idx     = op_idx,
                    key        = opc_pool[op_idx] * M_S + M_OFF,
                }
            end
        end

        assert(#handlers == #opc_pool, "VM handler extraction mismatch")

        local skip_line = {}
        for hi, h in ipairs(handlers) do
            local search_to = handlers[hi + 1]
                and (handlers[hi + 1].start_line - 1) or #lines
            local found_end = h.start_line
            for i = h.start_line + 1, search_to do
                if lines[i] == "        end" then
                    found_end = i
                    break
                end
            end
            h.end_line = found_end

            local body = {}
            for i = h.start_line + 1, h.end_line - 1 do
                body[#body + 1] = lines[i]
            end
            h.body = table.concat(body, "\n")

            for i = h.start_line, h.end_line do
                skip_line[i] = true
            end
        end

        -- Also remove "local __dpt__ = {}"
        for i, line in ipairs(lines) do
            if line:match("^%s*local __dpt__ = %{%}$") then
                skip_line[i] = true
                break
            end
        end

        -- Inject realistic decoy handler leaves indistinguishable from real VM ops
        if decoy_opcs and #decoy_opcs > 0 then
            local S, P = N.NAME_STK, N.NAME_SP
            local L_, PC = N.NAME_LOC, N.NAME_PC
            local C_, K_ = N.NAME_CONSTS, N.NAME_KFN
            local BX, IV = N.NAME_BOX, VN.VINST
            local SA, SB, SC = tostring(N.SLOT_A), tostring(N.SLOT_B), tostring(N.SLOT_C)
            local MP_, MRK = N.NAME_MP, N.NAME_MRK
            local decoy_gens = {
                function()
                    local v = mangle()
                    return ("            local %s=%s[%s[%s]];%s=%s+1;%s[%s]=%s and %s[1] or nil"):format(v, L_, IV, SA, P, P, S, P, v, v)
                end,
                function()
                    local v = mangle()
                    return ("            local %s=%s[%s];%s[%s]=nil;%s=%s-1;%s=%s+%s[%s]*0+%s"):format(v, S, P, S, P, P, P, PC, PC, IV, SB, obf_const(0))
                end,
                function()
                    local r, l = mangle(), mangle()
                    return ("            local %s=%s[%s];%s[%s]=nil;%s=%s-1;local %s=%s[%s];%s[%s]=(%s+%s)"):format(r, S, P, S, P, P, P, l, S, P, S, P, l, r)
                end,
                function()
                    local t, k = mangle(), mangle()
                    return ("            local %s=%s[%s];%s[%s]=nil;%s=%s-1;local %s=%s[%s];%s[%s]=%s[%s]"):format(k, S, P, S, P, P, P, t, S, P, S, P, t, k)
                end,
                function()
                    local s = mangle()
                    return ("            local %s=%s[%s];if not %s then %s=%s+%s[%s] else %s[%s]=nil;%s=%s-1 end"):format(s, S, P, s, PC, PC, IV, SA, S, P, P, P)
                end,
                function()
                    local b = mangle()
                    return ("            local %s=%s[%s[%s]];if not %s then %s[%s[%s]]=%s(%s[%s]) else %s[1]=%s[%s] end;%s[%s]=nil;%s=%s-1"):format(b, L_, IV, SA, b, L_, IV, SA, BX, S, P, b, S, P, S, P, P, P)
                end,
                function()
                    local k, v = mangle(), mangle()
                    return ("            local %s=%s(%s[%s[%s]]);local %s=%s[%s];%s[%s]=nil;%s=%s-1;%s[%s]=%s or %s"):format(k, K_, C_, IV, SA, v, S, P, S, P, P, P, S, P, k, v)
                end,
                function()
                    local x = mangle()
                    return ("            local %s=%s[%s];%s[%s]=nil;%s=%s-1;%s[%s[%s]]=%s(%s)"):format(x, S, P, S, P, P, P, L_, IV, SA, BX, x)
                end,
                function()
                    local b, n = mangle(), mangle()
                    return ("            local %s=%s[%s];%s[%s]=nil;%s=%s-1;local %s=%s-%s;if %s>0 then %s=%s+%s[%s] end"):format(b, MRK, MP_, MRK, MP_, MP_, MP_, n, P, b, n, PC, PC, IV, SC)
                end,
                function()
                    local idx, lim = mangle(), mangle()
                    return ("            local %s=%s[%s[%s]];local %s=%s[%s[%s]+1];if %s and %s and %s[1]<=%s[1] then %s=%s+%s[%s] end"):format(idx, L_, IV, SA, lim, L_, IV, SA, idx, lim, idx, lim, PC, PC, IV, SB)
                end,
                function()
                    local u = mangle()
                    return ("            local %s=%s[%s];%s=%s+1;%s[%s]=(%s==nil)"):format(u, S, P, P, P, S, P, u)
                end,
                function()
                    local v = mangle()
                    return ("            local %s=%s[%s];%s[%s]=nil;%s=%s-1;%s=%s+%s"):format(v, S, P, S, P, P, P, PC, PC, obf_const(1))
                end,
                function()
                    local n, t = mangle(), mangle()
                    return ("            local %s=%s[%s];local %s={};for _=1,%s do %s[#%s+1]=%s[%s] end;%s=%s+1;%s[%s]=%s"):format(n, IV, SA, t, n, t, t, S, P, P, P, S, P, t)
                end,
                function()
                    local v = mangle()
                    return ("            local %s=%s(%s[%s[%s]]);%s=%s+1;%s[%s]=%s"):format(v, K_, C_, IV, SB, P, P, S, P, v)
                end,
            }
            for di, raw_opc in ipairs(decoy_opcs) do
                local gen = decoy_gens[((di - 1) % #decoy_gens) + 1]
                handlers[#handlers + 1] = {
                    start_line = 0,
                    op_idx     = N.N_OPS and (N.N_OPS + di) or (100 + di),
                    key        = raw_opc * M_S + M_OFF,
                    body       = gen(),
                }
            end
        end

        -- Sort ascending by masked dispatch key
        table.sort(handlers, function(a, b) return a.key < b.key end)

        local function build_tree(lo, hi, out, indent)
            if lo == hi then
                local h = handlers[lo]
                if math.random(2) == 1 then
                    out[#out + 1] = indent .. "if " .. VOP_NAME .. " == " .. obf_const(h.key) .. " then"
                    out[#out + 1] = h.body
                    out[#out + 1] = indent .. "else"
                    out[#out + 1] = indent .. "    " .. ERR_NAME .. "()"
                    out[#out + 1] = indent .. "end"
                else
                    out[#out + 1] = indent .. "if " .. VOP_NAME .. " ~= " .. obf_const(h.key) .. " then"
                    out[#out + 1] = indent .. "    " .. ERR_NAME .. "()"
                    out[#out + 1] = indent .. "else"
                    out[#out + 1] = h.body
                    out[#out + 1] = indent .. "end"
                end
                return
            end

            if hi == lo + 1 and math.random(2) == 1 then
                local h1, h2 = handlers[lo], handlers[hi]
                if math.random(2) == 1 then h1, h2 = h2, h1 end
                out[#out + 1] = indent .. "if " .. VOP_NAME .. " == " .. obf_const(h1.key) .. " then"
                out[#out + 1] = h1.body
                out[#out + 1] = indent .. "elseif " .. VOP_NAME .. " == " .. obf_const(h2.key) .. " then"
                out[#out + 1] = h2.body
                out[#out + 1] = indent .. "else"
                out[#out + 1] = indent .. "    " .. ERR_NAME .. "()"
                out[#out + 1] = indent .. "end"
                return
            end

            local mid = math.floor((lo + hi) / 2)
            if hi - lo >= 4 and math.random(3) == 1 then
                mid = mid + (math.random(2) == 1 and -1 or 0)
            end
            local pivot_lo   = handlers[mid].key
            local pivot_next = handlers[mid + 1].key
            local form = math.random(4)
            local next_indent = indent .. "    "

            if form == 1 then
                out[#out + 1] = indent .. "if " .. VOP_NAME .. " <= " .. obf_const(pivot_lo) .. " then"
                build_tree(lo, mid, out, next_indent)
                out[#out + 1] = indent .. "else"
                build_tree(mid + 1, hi, out, next_indent)
                out[#out + 1] = indent .. "end"
            elseif form == 2 then
                out[#out + 1] = indent .. "if " .. VOP_NAME .. " > " .. obf_const(pivot_lo) .. " then"
                build_tree(mid + 1, hi, out, next_indent)
                out[#out + 1] = indent .. "else"
                build_tree(lo, mid, out, next_indent)
                out[#out + 1] = indent .. "end"
            elseif form == 3 then
                out[#out + 1] = indent .. "if " .. VOP_NAME .. " < " .. obf_const(pivot_next) .. " then"
                build_tree(lo, mid, out, next_indent)
                out[#out + 1] = indent .. "else"
                build_tree(mid + 1, hi, out, next_indent)
                out[#out + 1] = indent .. "end"
            else
                out[#out + 1] = indent .. "if " .. VOP_NAME .. " >= " .. obf_const(pivot_next) .. " then"
                build_tree(mid + 1, hi, out, next_indent)
                out[#out + 1] = indent .. "else"
                build_tree(lo, mid, out, next_indent)
                out[#out + 1] = indent .. "end"
            end
        end

        local tree_lines = {}
        build_tree(1, #handlers, tree_lines, "            ")
        local tree_src = table.concat(tree_lines, "\n")

        local out = {}
        local replaced_tree = false
        for i, line in ipairs(lines) do
            if not skip_line[i] then
                if line:match("^%s*__DISPATCH_TREE__%s*$") then
                    out[#out + 1] = tree_src
                    replaced_tree = true
                else
                    out[#out + 1] = line
                end
            end
        end
        assert(replaced_tree, "Failed to locate __DISPATCH_TREE__ placeholder")
        vm_src = table.concat(out, "\n")
    end

    return vm_src, dec_src
end

return M
