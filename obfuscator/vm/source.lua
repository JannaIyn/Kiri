
local M = {}

M.OP_NAMES = {
    "LOADK","LOADNIL","LOADBOOL","LOADVARARG",
    "GETLOCAL","SETLOCAL","GETUPVAL","SETUPVAL","GETGLOBAL","SETGLOBAL",
    "NEWTABLE","GETTABLE","SETTABLE","SETLIST",
    "ADD","SUB","MUL","DIV","MOD","POW","UNM","LEN","CONCAT","NOT",
    "EQ","NEQ","LT","LE","GT","GE",
    "JMP","JMPF","JMPT","JMPF_NP","JMPT_NP","POP","DUP",
    "CALL","RETURN","CLOSURE","SELF",
    "FORNUM_PREP","FORNUM_LOOP","FORGEN_LOOP",
    "MARK","UNPACK_TO","ITERWRAP","SETLIST_MULTI",
    "NEWLOCAL","CRASH",
}

M.OP = {}
for i, name in ipairs(M.OP_NAMES) do M.OP[name] = i end

M.VM_SOURCE = [==[
local function __vm__(__main__, __env__, __mk__, __CHAR__, __opx__)
    local __unpack__  = table.unpack or unpack
    local __select__  = select
    local function __pack__(...) return __select__('#', ...), { ... } end
    local __typet__   = type({})
    local __next__    = next
    local __getmt__   = getmetatable
    local function __box__(v) return {v} end
    local function __btc__(t, lo, hi)
        if lo > hi then return "" end
        if lo == hi then return t[lo] end
        local __ld__ = hi - lo
        local __lm__ = lo + (__ld__ - __ld__ % 2) / 2
        return __btc__(t, lo, __lm__) .. __btc__(t, __lm__ + 1, hi)
    end
    local __tc__ = table and table.concat
    local __kcache__ = {}
    local function __K__(c)
        if type(c) == __typet__ and c.__fld_e__ then
            local __lcached__ = __kcache__[c]
            if __lcached__ then return __lcached__ end
            local __lenc__  = c.__fld_e__
            local __lsalt__ = c.__fld_s__
            local __ln__    = #__lenc__
            local __lmk__   = __mk__
            local __lmkl__  = #__lmk__
            local __lout__  = {}
            if c.__fld_r__ then
                local __lR__  = c.__fld_r__
                local __lr1__ = __lR__[1]
                local __lr2__ = __lR__[2]
                local __lr3__ = __lR__[3]
                local __lsl__ = #__lsalt__
                local __lprev__ = (__lr1__ + __lr2__ + __lr3__) % 256
                for __li__ = 1, __ln__ do
                    local __lmkb__ = __lmk__[((__li__-1)%__lmkl__)+1]
                    local __lsb__  = __lsalt__[((__li__-1)%__lsl__)+1]
                    local __lderv__ = (__lmkb__*__lr2__+__lr3__+__lsb__*__lr1__+__lprev__)%256
                    local __leb__ = __lenc__[__li__]
                    local __la__ = __leb__
                    local __lr__
                    if __bxor__ then
                        __lr__ = __bxor__(__la__, __lderv__)
                    else
                        __lr__ = __xtab__[(__la__ - __la__ % 16) + (__lderv__ - __lderv__ % 16) / 16] * 16 + __xtab__[(__la__ % 16) * 16 + (__lderv__ % 16)]
                    end
                    __lprev__ = (__lprev__ + __leb__ * __lr1__ + __li__) % 256
                    __lout__[__li__] = __CHAR__[__lr__]
                end
            else
                local __lsl__   = #__lsalt__
                local __lkl__   = __lsl__ + __lmkl__
                for __li__ = 1, __ln__ do
                    local __lidx__ = ((__li__ - 1) % __lkl__) + 1
                    local __lkb__
                    if __lidx__ <= __lsl__ then __lkb__ = __lsalt__[__lidx__]
                    else __lkb__ = __lmk__[__lidx__ - __lsl__] end
                    local __la__ = __lenc__[__li__]
                    local __lr__
                    if __bxor__ then
                        __lr__ = __bxor__(__la__, __lkb__)
                    else
                        __lr__ = __xtab__[(__la__ - __la__ % 16) + (__lkb__ - __lkb__ % 16) / 16] * 16 + __xtab__[(__la__ % 16) * 16 + (__lkb__ % 16)]
                    end
                    __lout__[__li__] = __CHAR__[__lr__]
                end
            end
            local __lresult__ = __tc__ and __tc__(__lout__, "", 1, __ln__) or __btc__(__lout__, 1, __ln__)
            if c.__fld_n__ then
                local __lnum__ = tonumber(__lresult__)
                if not __lnum__ then
                    if __lresult__ == "inf" then __lnum__ = 1/0
                    elseif __lresult__ == "-inf" then __lnum__ = -1/0
                    else __lnum__ = 0/0 end
                end
                __kcache__[c] = __lnum__
                return __lnum__
            end
            __kcache__[c] = __lresult__
            return __lresult__
        end
        return c
    end

    local function __exec__(__prt__, __args__, __upvals__, __varargs__)
        local __code__   = __prt__.__fld_c__
        local __consts__ = __prt__.__fld_k__
        local __protos__ = __prt__.__fld_p__
        local __stk__    = {}
        local __mrk__    = {}
        local __loc__    = {}
        local __sp__     = 0
        local __mp__     = 0
        local __pc__     = 1
        local __coden__  = #__code__
        local __ret__    = nil
        local __ret_n__  = 0

        for __li__ = 1, __prt__.__fld_np__ do
            __loc__[__li__] = __box__(__args__[__li__])
        end

        local __dpt__ = {}
        __dpt__[1] = function(__ins_v__)
            __sp__ = __sp__ + 1; __stk__[__sp__] = __K__(__consts__[__ins_v__[__slot_a__]])
        end
        __dpt__[2] = function(__ins_v__)
            __sp__ = __sp__ + 1; __stk__[__sp__] = nil
        end
        __dpt__[3] = function(__ins_v__)
            __sp__ = __sp__ + 1; __stk__[__sp__] = (__ins_v__[__slot_a__] == 1)
        end
        __dpt__[4] = function(__ins_v__)
            local __ln__ = __ins_v__[__slot_a__]
            if __ln__ == -1 then
                for __li__ = 1, (__varargs__.n or #__varargs__) do __sp__ = __sp__ + 1; __stk__[__sp__] = __varargs__[__li__] end
            else
                for __li__ = 1, __ln__ do __sp__ = __sp__ + 1; __stk__[__sp__] = __varargs__[__li__] end
            end
        end
        __dpt__[5] = function(__ins_v__)
            local __lb_getloc__ = __loc__[__ins_v__[__slot_a__]]
            __sp__ = __sp__ + 1
            if __lb_getloc__ then __stk__[__sp__] = __lb_getloc__[1] else __stk__[__sp__] = nil end
        end
        __dpt__[6] = function(__ins_v__)
            local __lb_setloc__ = __loc__[__ins_v__[__slot_a__]]
            if not __lb_setloc__ then
                __loc__[__ins_v__[__slot_a__]] = __box__(__stk__[__sp__])
            else
                __lb_setloc__[1] = __stk__[__sp__]
            end
            __stk__[__sp__] = nil; __sp__ = __sp__ - 1
        end
        __dpt__[49] = function(__ins_v__)
            __loc__[__ins_v__[__slot_a__]] = __box__(__stk__[__sp__])
            __stk__[__sp__] = nil; __sp__ = __sp__ - 1
        end
        __dpt__[7] = function(__ins_v__)
            __sp__ = __sp__ + 1; __stk__[__sp__] = __upvals__[__ins_v__[__slot_a__]][1]
        end
        __dpt__[8] = function(__ins_v__)
            __upvals__[__ins_v__[__slot_a__]][1] = __stk__[__sp__]
            __stk__[__sp__] = nil; __sp__ = __sp__ - 1
        end
        __dpt__[9] = function(__ins_v__)
            __sp__ = __sp__ + 1; __stk__[__sp__] = __env__[__K__(__consts__[__ins_v__[__slot_a__]])]
        end
        __dpt__[10] = function(__ins_v__)
            __env__[__K__(__consts__[__ins_v__[__slot_a__]])] = __stk__[__sp__]
            __stk__[__sp__] = nil; __sp__ = __sp__ - 1
        end
        __dpt__[11] = function(__ins_v__)
            __sp__ = __sp__ + 1; __stk__[__sp__] = {}
        end
        __dpt__[12] = function(__ins_v__)
            local __lk__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            local __lt__ = __stk__[__sp__]
            __stk__[__sp__] = __lt__[__lk__]
        end
        __dpt__[13] = function(__ins_v__)
            local __lv__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            local __lk__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            local __lt__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            __lt__[__lk__] = __lv__
        end
        __dpt__[14] = function(__ins_v__)
            local __ln__ = __ins_v__[__slot_a__]; local __lbase__ = __ins_v__[__slot_b__]
            local __lbuf__ = {}
            for __li__ = __ln__, 1, -1 do
                __lbuf__[__li__] = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            end
            local __lt__ = __stk__[__sp__]
            for __li__ = 1, __ln__ do __lt__[__lbase__ + __li__ - 1] = __lbuf__[__li__] end
        end
        __dpt__[15] = function(__ins_v__)
            __BODY_ADD__
        end
        __dpt__[16] = function(__ins_v__)
            __BODY_SUB__
        end
        __dpt__[17] = function(__ins_v__)
            __BODY_MUL__
        end
        __dpt__[18] = function(__ins_v__)
            __BODY_DIV__
        end
        __dpt__[19] = function(__ins_v__)
            __BODY_MOD__
        end
        __dpt__[20] = function(__ins_v__)
            __BODY_POW__
        end
        __dpt__[21] = function(__ins_v__)
            __stk__[__sp__] = -__stk__[__sp__]
        end
        __dpt__[22] = function(__ins_v__)
            __stk__[__sp__] = #__stk__[__sp__]
        end
        __dpt__[23] = function(__ins_v__)
            local __ln__ = __ins_v__[__slot_a__]
            local __lparts__ = {}
            for __li__ = __ln__, 1, -1 do
                __lparts__[__li__] = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            end
            for __li__ = 1, __ln__ do __lparts__[__li__] = tostring(__lparts__[__li__]) end
            __sp__ = __sp__ + 1; __stk__[__sp__] = __tc__ and __tc__(__lparts__, "", 1, __ln__) or __btc__(__lparts__, 1, __ln__)
        end
        __dpt__[24] = function(__ins_v__)
            __stk__[__sp__] = not __stk__[__sp__]
        end
        __dpt__[25] = function(__ins_v__)
            __BODY_EQ__
        end
        __dpt__[26] = function(__ins_v__)
            __BODY_NEQ__
        end
        __dpt__[27] = function(__ins_v__)
            __BODY_LT__
        end
        __dpt__[28] = function(__ins_v__)
            __BODY_LE__
        end
        __dpt__[29] = function(__ins_v__)
            __BODY_GT__
        end
        __dpt__[30] = function(__ins_v__)
            __BODY_GE__
        end
        __dpt__[31] = function(__ins_v__)
            __pc__ = __pc__ + __ins_v__[__slot_a__]
        end
        __dpt__[32] = function(__ins_v__)
            local __lv_jmpf__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            if not __lv_jmpf__ then __pc__ = __pc__ + __ins_v__[__slot_a__] end
        end
        __dpt__[33] = function(__ins_v__)
            local __lv_jmpt__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            if __lv_jmpt__ then __pc__ = __pc__ + __ins_v__[__slot_a__] end
        end
        __dpt__[34] = function(__ins_v__)
            if not __stk__[__sp__] then __pc__ = __pc__ + __ins_v__[__slot_a__]
            else __stk__[__sp__] = nil; __sp__ = __sp__ - 1 end
        end
        __dpt__[35] = function(__ins_v__)
            if __stk__[__sp__] then __pc__ = __pc__ + __ins_v__[__slot_a__]
            else __stk__[__sp__] = nil; __sp__ = __sp__ - 1 end
        end
        __dpt__[36] = function(__ins_v__)
            local __ln__ = __ins_v__[__slot_a__]
            for __li__ = 1, __ln__ do __stk__[__sp__] = nil; __sp__ = __sp__ - 1 end
        end
        __dpt__[37] = function(__ins_v__)
            __sp__ = __sp__ + 1; __stk__[__sp__] = __stk__[__sp__ - 1]
        end
        __dpt__[38] = function(__ins_v__)
            local __nargs__ = __ins_v__[__slot_a__]; local __nrets__ = __ins_v__[__slot_b__]
            local __cargs__
            local __fn_idx__
            if __nargs__ == -1 then
                local __lbase__ = __mrk__[__mp__]; __mrk__[__mp__] = nil; __mp__ = __mp__ - 1
                local __nact__ = __sp__ - __lbase__
                __cargs__ = {}
                for __li__ = 1, __nact__ do __cargs__[__li__] = __stk__[__lbase__ + __li__] end
                for __li__ = 1, __nact__ do __stk__[__sp__] = nil; __sp__ = __sp__ - 1 end
                __fn_idx__ = __sp__
                __cargs__.n = __nact__
            else
                __cargs__ = {}
                for __li__ = __nargs__, 1, -1 do
                    __cargs__[__li__] = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
                end
                __cargs__.n = __nargs__
                __fn_idx__ = __sp__
            end
            local __lfn__ = __stk__[__fn_idx__]; __stk__[__fn_idx__] = nil; __sp__ = __sp__ - 1
            local __nrets_a__, __vrets__ = __pack__(__lfn__(__unpack__(__cargs__, 1, __cargs__.n)))
            if __nrets__ == -1 then
                for __li__ = 1, __nrets_a__ do __sp__ = __sp__ + 1; __stk__[__sp__] = __vrets__[__li__] end
            else
                for __li__ = 1, __nrets__ do __sp__ = __sp__ + 1; __stk__[__sp__] = __vrets__[__li__] end
            end
        end
        __dpt__[39] = function(__ins_v__)
            local __ln__ = __ins_v__[__slot_a__]
            if __ln__ == -1 then
                local __lbase__ = __mrk__[__mp__]; __mrk__[__mp__] = nil; __mp__ = __mp__ - 1
                local __nact__ = __sp__ - __lbase__
                __ret__ = {}; __ret_n__ = __nact__
                for __li__ = 1, __nact__ do __ret__[__li__] = __stk__[__lbase__ + __li__] end
            else
                __ret__ = {}; __ret_n__ = __ln__
                for __li__ = __ln__, 1, -1 do
                    __ret__[__li__] = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
                end
            end
            __pc__ = __coden__ + 1
        end
        __dpt__[40] = function(__ins_v__)
            local __lp__ = __protos__[__K__(__ins_v__[__slot_a__])]
            local __desc__ = __ins_v__[__slot_b__]
            local __vupv__ = {}
            for __li__ = 1, #__desc__ do
                local __ld__ = __desc__[__li__]
                local __lkind__, __lidx__ = __K__(__ld__[1]), __K__(__ld__[2])
                if __lkind__ == 0 then
                    if not __loc__[__lidx__] then __loc__[__lidx__] = __box__(nil) end
                    __vupv__[__li__] = __loc__[__lidx__]
                else
                    __vupv__[__li__] = __upvals__[__lidx__]
                end
            end
            local function __closure__(...)
                local __n_args__ = __select__('#', ...)
                local __vpa__ = { ... }
                local __va_loc__
                if __lp__.__fld_va__ then
                    __va_loc__ = {}
                    for __lj__ = __lp__.__fld_np__ + 1, __n_args__ do
                        __va_loc__[__lj__ - __lp__.__fld_np__] = __vpa__[__lj__]
                    end
                    __va_loc__.n = __n_args__ - __lp__.__fld_np__
                    if __va_loc__.n < 0 then __va_loc__.n = 0 end
                else
                    __va_loc__ = {n = 0}
                end
                return __exec__(__lp__, __vpa__, __vupv__, __va_loc__)
            end
            __sp__ = __sp__ + 1; __stk__[__sp__] = __closure__
        end
        __dpt__[41] = function(__ins_v__)
            local __lk__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            local __lt__ = __stk__[__sp__]
            __stk__[__sp__] = __lt__[__lk__]
            __sp__ = __sp__ + 1; __stk__[__sp__] = __lt__
        end
        __dpt__[42] = function(__ins_v__)
            local __lstep__  = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            local __llimit__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            local __linit__  = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            local __lslot__ = __ins_v__[__slot_a__]
            __loc__[__lslot__]     = __box__(__linit__ - __lstep__)
            __loc__[__lslot__ + 1] = __box__(__llimit__)
            __loc__[__lslot__ + 2] = __box__(__lstep__)
            __pc__ = __pc__ + __ins_v__[__slot_b__]
        end
        __dpt__[43] = function(__ins_v__)
            local __lslot__ = __ins_v__[__slot_a__]
            local __li__    = __loc__[__lslot__][1] + __loc__[__lslot__ + 2][1]
            local __llimit__ = __loc__[__lslot__ + 1][1]
            local __lstep__  = __loc__[__lslot__ + 2][1]
            local __lcont__  = (__lstep__ >= 0 and __li__ <= __llimit__) or (__lstep__ < 0 and __li__ >= __llimit__)
            if __lcont__ then
                __loc__[__lslot__][1] = __li__
                __loc__[__lslot__ + 3] = __box__(__li__)
                __pc__ = __pc__ + __ins_v__[__slot_b__]
            end
        end
        __dpt__[44] = function(__ins_v__)
            local __lbase__ = __ins_v__[__slot_a__]; local __lnvars__ = __ins_v__[__slot_b__]; local __loffset__ = __ins_v__[__slot_c__]
            local __lfn__ = __loc__[__lbase__][1]
            if type(__lfn__) ~= "function" then
                local __lmt__ = __getmt__ and __getmt__(__lfn__) or nil
                local __lit__ = __lmt__ and __lmt__.__iter
                if __lit__ then
                    local __lf2__, __ls2__, __lc2__ = __lit__(__lfn__)
                    __loc__[__lbase__][1]     = __lf2__
                    __loc__[__lbase__ + 1][1] = __ls2__
                    __loc__[__lbase__ + 2][1] = __lc2__
                    __lfn__ = __lf2__
                elseif type(__lfn__) == __typet__ then
                    __loc__[__lbase__ + 1][1] = __lfn__
                    __loc__[__lbase__ + 2][1] = nil
                    __loc__[__lbase__][1]     = __next__
                    __lfn__ = __next__
                end
            end
            local __lst__  = __loc__[__lbase__ + 1][1]
            local __lctrl__ = __loc__[__lbase__ + 2][1]
            if __lfn__ ~= nil then
                local __lrets__ = { __lfn__(__lst__, __lctrl__) }
                if __lrets__[1] ~= nil then
                    __loc__[__lbase__ + 2][1] = __lrets__[1]
                    for __li__ = 1, __lnvars__ do
                        __loc__[__lbase__ + 2 + __li__] = __box__(__lrets__[__li__])
                    end
                    __pc__ = __pc__ + __loffset__
                end
            end
        end
        __dpt__[45] = function(__ins_v__)
            __mp__ = __mp__ + 1; __mrk__[__mp__] = __sp__
        end
        __dpt__[46] = function(__ins_v__)
            local __ln__ = __ins_v__[__slot_a__]
            local __lbase__ = __mrk__[__mp__]; __mrk__[__mp__] = nil; __mp__ = __mp__ - 1
            local __nact__ = __sp__ - __lbase__
            if __nact__ < __ln__ then
                for __li__ = __nact__ + 1, __ln__ do __sp__ = __sp__ + 1; __stk__[__sp__] = nil end
            elseif __nact__ > __ln__ then
                for __li__ = __nact__, __ln__ + 1, -1 do __stk__[__sp__] = nil; __sp__ = __sp__ - 1 end
            end
        end
        __dpt__[48] = function(__ins_v__)
            local __lbase_idx__ = __ins_v__[__slot_a__]
            local __lbase__ = __mrk__[__mp__]; __mrk__[__mp__] = nil; __mp__ = __mp__ - 1
            local __nact__ = __sp__ - __lbase__
            local __lbuf__ = {}
            for __li__ = 1, __nact__ do __lbuf__[__li__] = __stk__[__lbase__ + __li__] end
            for __li__ = 1, __nact__ do __stk__[__sp__] = nil; __sp__ = __sp__ - 1 end
            local __lt__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            for __li__ = 1, __nact__ do __lt__[__lbase_idx__ + __li__ - 1] = __lbuf__[__li__] end
        end
        __dpt__[47] = function(__ins_v__)
            local __lv__ = __stk__[__sp__]; __stk__[__sp__] = nil; __sp__ = __sp__ - 1
            if type(__lv__) == __typet__ then
                __sp__ = __sp__ + 1; __stk__[__sp__] = __next__
                __sp__ = __sp__ + 1; __stk__[__sp__] = __lv__
                __sp__ = __sp__ + 1; __stk__[__sp__] = nil
            else
                local __lmt__ = __getmt__ and __getmt__(__lv__) or nil
                local __lit__ = __lmt__ and __lmt__.__iter
                if __lit__ then
                    local __lf__, __lst__, __lctrl__ = __lit__(__lv__)
                    __sp__ = __sp__ + 1; __stk__[__sp__] = __lf__
                    __sp__ = __sp__ + 1; __stk__[__sp__] = __lst__
                    __sp__ = __sp__ + 1; __stk__[__sp__] = __lctrl__
                else
                    __sp__ = __sp__ + 1; __stk__[__sp__] = __lv__
                    __sp__ = __sp__ + 1; __stk__[__sp__] = nil
                    __sp__ = __sp__ + 1; __stk__[__sp__] = nil
                end
            end
        end
        __dpt__[50] = function(__ins_v__)
            __code__ = nil; __consts__ = nil; __protos__ = nil
            __loc__ = nil; __stk__ = nil; __pc__ = __coden__ + 1
            __err__()
        end

        while __pc__ <= __coden__ do
            local __cur_pc__ = __pc__
            local __ins_v__  = __code__[__cur_pc__]
            __pc__ = __pc__ + 1
            local __op_v__   = __UNMASK_OP__
            __DISPATCH_TREE__
        end
        if __ret__ then
            return __unpack__(__ret__, 1, __ret_n__)
        end
    end

    return __exec__(__main__, {}, {}, {n=0})
end
]==]

return M
