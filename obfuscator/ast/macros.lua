
local C = require('obfuscator.ast.common')
local rnd_id = C.rnd_id
local N, S, ID, TRU, FLS = C.N, C.S, C.ID, C.TRU, C.FLS
local BINOP, UNOP, ASSIGN, LOCAL, BLOCK, IF =
      C.BINOP, C.UNOP, C.ASSIGN, C.LOCAL, C.BLOCK, C.IF

local M = {}

local MACRO_NAMES = {
    KIRI_NO_VIRTUALIZE = true,
    KIRI_JIT           = true,
    KIRI_VIRTUALIZE    = true,
    KIRI_CRASH         = true,
    KIRI_ENCSTR        = true,
    KIRI_ENCNUM        = true,
    KIRI_OBFUSCATED    = true,
    KIRI_ANTI_HOOK     = true,
    KIRI_CHECK_PLACE   = true,
    KIRI_CHECK_GAME    = true,
    KIRI_JUNK          = true,
    KIRI_DEBUG         = true,
    KIRI_DEBUG_ONLY    = true,
    KIRI_SPLIT_VAL     = true,
    KIRI_BUILD_ID      = true,
    KIRI_TIMESTAMP     = true,
}

local function walk_func_tree(func_node, on_func, on_root_func)
    if not func_node or func_node.type ~= 'func' then return end
    if on_root_func then
        if on_root_func(func_node) == false then return end
    end
    local walk_expr, walk_stmt, walk_block
    walk_expr = function(e)
        if not e then return end
        local t = e.type
        if t == 'func' then
            if on_func(e) ~= false then
                walk_block(e.body)
            end
        elseif t == 'paren' then
            walk_expr(e.inner)
        elseif t == 'binop' then
            walk_expr(e.a); walk_expr(e.b)
        elseif t == 'unop' then
            walk_expr(e.a)
        elseif t == 'index' then
            walk_expr(e.obj); walk_expr(e.key)
        elseif t == 'call' then
            walk_expr(e.fn)
            for _, a in ipairs(e.args) do walk_expr(a) end
        elseif t == 'mcall' then
            walk_expr(e.obj)
            for _, a in ipairs(e.args) do walk_expr(a) end
        elseif t == 'table' then
            for _, f in ipairs(e.fields) do
                if f.kind == 'hash' then walk_expr(f.key) end
                walk_expr(f.val)
            end
        end
    end
    walk_stmt = function(s)
        local t = s.type
        if t == 'local' then
            for _, e in ipairs(s.exprs) do walk_expr(e) end
        elseif t == 'assign' then
            for _, e in ipairs(s.targets) do walk_expr(e) end
            for _, e in ipairs(s.exprs) do walk_expr(e) end
        elseif t == 'call_stmt' then
            walk_expr(s.expr)
        elseif t == 'return' then
            for _, e in ipairs(s.exprs) do walk_expr(e) end
        elseif t == 'if' then
            for i = 1, #s.conds do
                walk_expr(s.conds[i])
                walk_block(s.blocks[i])
            end
            if s.else_block then walk_block(s.else_block) end
        elseif t == 'while' then
            walk_expr(s.cond); walk_block(s.body)
        elseif t == 'repeat' then
            walk_block(s.body); walk_expr(s.cond)
        elseif t == 'fornum' then
            walk_expr(s.init); walk_expr(s.limit)
            if s.step then walk_expr(s.step) end
            walk_block(s.body)
        elseif t == 'forgen' then
            for _, e in ipairs(s.exprs) do walk_expr(e) end
            walk_block(s.body)
        elseif t == 'do' then
            walk_block(s.body)
        elseif t == 'funcdecl' and s.body then
            walk_expr(s.body)
        end
    end
    walk_block = function(blk)
        if not blk then return end
        for _, s in ipairs(blk.stmts) do walk_stmt(s) end
    end
    walk_block(func_node.body)
end

local function mark_fast_recursive(func_node)
    if not func_node or func_node.type ~= 'func' or func_node.fast or func_node.force_virt then
        return
    end
    walk_func_tree(func_node, function(e)
        if e.force_virt then return false end
        if e.fast then return false end
        e.fast = true
        return true
    end, function(root)
        root.fast = true
        return true
    end)
end

local function mark_virt_recursive(func_node)
    if not func_node or func_node.type ~= 'func' then return end
    walk_func_tree(func_node, function(e)
        if e.fast then return false end
        if e.force_virt then return false end
        e.force_virt = true
        return true
    end, function(root)
        root.fast = nil
        root.force_virt = true
        return true
    end)
end

local function encode_byte_expr(b)
    local k1 = math.random(17, 199)
    local k2 = math.random(3, 89)
    local mode = math.random(3)
    if mode == 1 then
        return BINOP('-', BINOP('+', N(b + k1), N(k2)), N(k1 + k2))
    elseif mode == 2 then
        local a = math.random(2, 9)
        local q = math.floor((b + k1) / a)
        local r = (b + k1) - a * q
        return BINOP('-', BINOP('+', BINOP('*', N(a), N(q)), N(r)), N(k1))
    else
        return BINOP('-', N(b + k1), N(k1))
    end
end

local function encode_string_ast(str)
    local len = #str
    if len == 0 then return S('') end
    local CHUNK = 24
    local parts = {}
    local idx = 1
    while idx <= len do
        local hi = math.min(len, idx + CHUNK - 1)
        local args = {}
        for j = idx, hi do
            args[#args + 1] = encode_byte_expr(str:byte(j))
        end
        parts[#parts + 1] = {
            type = 'call',
            fn = { type = 'index', obj = ID('string'), key = S('char') },
            args = args,
        }
        idx = hi + 1
    end
    local expr = parts[1]
    for i = 2, #parts do
        expr = BINOP('..', expr, parts[i])
    end
    if #parts > 1 then
        expr = { type = 'paren', inner = expr }
    end
    return expr
end

local function extract_number(e)
    if e.type == 'num' then return e.value end
    if e.type == 'unop' and e.op == '-' and e.a and e.a.type == 'num' then
        return -e.a.value
    end
    if e.type == 'paren' then return extract_number(e.inner) end
    return nil
end

local function encode_number_ast(v)
    if type(v) ~= 'number' or v ~= v or math.abs(v) >= 1e12 then
        return nil
    end
    if math.floor(v) == v then
        local A = math.random(5, 47)
        local P = math.random(17, 499)
        local target = v + P
        local B = math.floor(target / A)
        local R = target - A * B
        return {
            type = 'paren',
            inner = BINOP('-', BINOP('+', BINOP('*', N(A), N(B)), N(R)), N(P)),
        }
    else
        local P = math.random(17, 499)
        return {
            type = 'paren',
            inner = BINOP('-', N(v + P), N(P)),
        }
    end
end

local function CALL(fn, args)
    return { type = 'call', fn = fn, args = args or {} }
end

local function IDX(obj, key)
    return { type = 'index', obj = obj, key = key }
end

local function RET(exprs)
    return { type = 'return', exprs = exprs or {} }
end

local function CRASH_STMT()
    return { type = 'crash' }
end

local function make_opaque_false_expr()
    local mode = math.random(4)
    if mode == 1 then
        return BINOP('>', UNOP('#', { type = 'table', fields = {} }), N(math.random(1, 9)))
    elseif mode == 2 then
        local a = math.random(5, 89)
        local b = math.random(3, 77)
        return BINOP('<', BINOP('+', BINOP('*', N(a), N(a)), N(b)), N(0))
    elseif mode == 3 then
        local s1 = string.rep("x", math.random(6, 10))
        local s2 = string.rep("y", math.random(1, 3))
        return BINOP('<', UNOP('#', S(s1)), UNOP('#', S(s2)))
    else
        return UNOP('not', BINOP('==', UNOP('#', { type = 'table', fields = {} }), N(0)))
    end
end

local function make_junk_stmt()
    local v1, v2, v3 = rnd_id(), rnd_id(), rnd_id()
    local k1, k2 = math.random(100, 999), math.random(2, 19)
    local inner_dead = BLOCK({
        LOCAL({ v3 }, { BINOP('..', S(rnd_id()), S(rnd_id())) }),
        ASSIGN({ ID(v1) }, { BINOP('+', BINOP('*', ID(v1), N(k2)), UNOP('#', ID(v3))) }),
    })
    return IF({ make_opaque_false_expr() }, {
        BLOCK({
            LOCAL({ v1, v2 }, { N(k1), N(math.random(11, 97)) }),
            ASSIGN({ ID(v2) }, { BINOP('-', ID(v1), ID(v2)) }),
            IF({ make_opaque_false_expr() }, { inner_dead }, nil),
        })
    }, nil)
end

local function build_split_val_expr(arg)
    local num_val = extract_number(arg)
    if num_val ~= nil and type(num_val) == 'number' and num_val == num_val and math.abs(num_val) < 1e12 then
        local a, c
        if math.floor(num_val) == num_val then
            a = math.random(-4000, 4000)
            c = math.random(100, 8000)
        else
            a = math.random(17, 499)
            c = math.random(17, 499)
        end
        local b = num_val - a + c
        local s1, s2, s3 = rnd_id(), rnd_id(), rnd_id()
        local e1 = encode_number_ast(a) or N(a)
        local e2 = encode_number_ast(b) or N(b)
        local e3 = encode_number_ast(c) or N(c)
        local fn_node = {
            type = 'func',
            params = {},
            is_vararg = false,
            body = BLOCK({
                LOCAL({ s1 }, { e1 }),
                LOCAL({ s2 }, { e2 }),
                LOCAL({ s3 }, { e3 }),
                RET({ BINOP('-', BINOP('+', ID(s1), ID(s2)), ID(s3)) }),
            }),
        }
        return CALL({ type = 'paren', inner = fn_node }, {})
    end

    local pv, pm1, pm2, pp1, pp2 = rnd_id(), rnd_id(), rnd_id(), rnd_id(), rnd_id()
    local r1 = math.random(17, 999)
    local r2 = math.random(17, 999)
    local cond_bad = BINOP('or',
        BINOP('or',
            BINOP('~=', CALL(ID('type'), { ID(pv) }), S('number')),
            BINOP('~=', ID(pv), ID(pv))
        ),
        BINOP('>=', CALL(IDX(ID('math'), S('abs')), { ID(pv) }), N(1e12))
    )
    local fn_node = {
        type = 'func',
        params = { pv },
        is_vararg = false,
        body = BLOCK({
            IF({ cond_bad }, { BLOCK({ RET({ ID(pv) }) }) }, nil),
            LOCAL({ pm1 }, { encode_number_ast(r1) or N(r1) }),
            LOCAL({ pm2 }, { encode_number_ast(r2) or N(r2) }),
            LOCAL({ pp1 }, { BINOP('+', ID(pv), ID(pm1)) }),
            LOCAL({ pp2 }, { BINOP('-', ID(pm2), ID(pm1)) }),
            RET({ BINOP('-', BINOP('+', ID(pp1), ID(pp2)), ID(pm2)) }),
        }),
    }
    return CALL({ type = 'paren', inner = fn_node }, { arg })
end

local function build_antihook_expr(fn_arg, check_c)
    local vfn = rnd_id()
    local vdi = rnd_id()
    local stmts = {
        -- type(fn) ~= "function"
        IF({ BINOP('~=', CALL(ID('type'), { ID(vfn) }), S('function')) }, {
            BLOCK({ CRASH_STMT() })
        }, nil),
        -- isfunctionhooked and isfunctionhooked(fn)
        IF({
            BINOP('and',
                BINOP('==', CALL(ID('type'), { ID('isfunctionhooked') }), S('function')),
                CALL(ID('isfunctionhooked'), { ID(vfn) })
            )
        }, {
            BLOCK({ CRASH_STMT() })
        }, nil),
    }

    if check_c then
        -- iscclosure and not iscclosure(fn)
        stmts[#stmts + 1] = IF({
            BINOP('and',
                BINOP('==', CALL(ID('type'), { ID('iscclosure') }), S('function')),
                UNOP('not', CALL(ID('iscclosure'), { ID(vfn) }))
            )
        }, {
            BLOCK({ CRASH_STMT() })
        }, nil)

        -- debug.info / debug.getinfo check
        local dbg_info = IDX(ID('debug'), S('info'))
        local dbg_getinfo = IDX(ID('debug'), S('getinfo'))
        stmts[#stmts + 1] = IF({
            BINOP('==', CALL(ID('type'), { ID('debug') }), S('table'))
        }, {
            BLOCK({
                IF({
                    BINOP('==', CALL(ID('type'), { dbg_info }), S('function'))
                }, {
                    BLOCK({
                        IF({ BINOP('~=', CALL(dbg_info, { ID(vfn), S('s') }), S('[C]')) }, {
                            BLOCK({ CRASH_STMT() })
                        }, nil)
                    })
                }, BLOCK({
                    IF({
                        BINOP('==', CALL(ID('type'), { dbg_getinfo }), S('function'))
                    }, {
                        BLOCK({
                            LOCAL({ vdi }, { CALL(dbg_getinfo, { ID(vfn), S('S') }) }),
                            IF({
                                BINOP('and',
                                    ID(vdi),
                                    BINOP('~=', IDX(ID(vdi), S('what')), S('C'))
                                )
                            }, {
                                BLOCK({ CRASH_STMT() })
                            }, nil)
                        })
                    }, nil)
                }))
            })
        }, nil)
    end

    stmts[#stmts + 1] = RET({ ID(vfn) })

    local fn_node = {
        type = 'func',
        params = { vfn },
        is_vararg = false,
        body = BLOCK(stmts),
    }
    return CALL({ type = 'paren', inner = fn_node }, { fn_arg })
end

local function build_check_prop_expr(prop_name, id_exprs)
    if #id_exprs == 0 then
        return TRU()
    end
    local vg, vok, vid, vtg = rnd_id(), rnd_id(), rnd_id(), rnd_id()
    local gt_check = BINOP('and',
        BINOP('~=', CALL(ID('type'), { ID(vg) }), S('userdata')),
        BINOP('~=', CALL(ID('type'), { ID(vg) }), S('table'))
    )
    local match_cond = nil
    for _, expr in ipairs(id_exprs) do
        local num_v = extract_number(expr)
        local rhs = expr
        if num_v ~= nil then
            rhs = encode_number_ast(num_v) or expr
        end
        local eq = BINOP('==', ID(vid), rhs)
        if not match_cond then
            match_cond = eq
        else
            match_cond = BINOP('or', match_cond, eq)
        end
    end

    local probe_fn = {
        type = 'func',
        params = {},
        is_vararg = false,
        body = BLOCK({
            RET({ IDX(ID(vg), S(prop_name)) }),
        }),
    }

    local fn_node = {
        type = 'func',
        params = {},
        is_vararg = false,
        body = BLOCK({
            LOCAL({ vg }, { ID('game') }),
            IF({ gt_check }, { BLOCK({ CRASH_STMT() }) }, nil),
            LOCAL({ vok, vid }, { CALL(ID('pcall'), { probe_fn }) }),
            IF({ UNOP('not', ID(vok)) }, { BLOCK({ CRASH_STMT() }) }, nil),
            IF({ UNOP('not', { type = 'paren', inner = match_cond }) }, {
                BLOCK({ CRASH_STMT() })
            }, nil),
            RET({ TRU() }),
        }),
    }
    return CALL({ type = 'paren', inner = fn_node }, {})
end

local function is_macro_stub_stmt(s)
    if s.type == 'funcdecl' and s.target and s.target.type == 'name' then
        return MACRO_NAMES[s.target.value] == true
    end
    if s.type == 'local' and #s.names > 0 then
        for _, nm in ipairs(s.names) do
            if not MACRO_NAMES[nm] then return false end
        end
        return true
    end
    if s.type == 'assign' and #s.targets > 0 then
        for _, tg in ipairs(s.targets) do
            if tg.type ~= 'name' or not MACRO_NAMES[tg.value] then return false end
        end
        return true
    end
    return false
end

function M.apply(ast)
    local build_id = string.format(
        "kiri_%04x%04x%04x",
        math.random(0, 0xFFFF),
        math.random(0, 0xFFFF),
        math.random(0, 0xFFFF)
    )
    local build_ts = (os and os.date) and os.date("!%Y-%m-%dT%H:%M:%SZ") or tostring((os and os.time) and os.time() or 0)

    local scope_stack = {{}}
    local function push() scope_stack[#scope_stack + 1] = {} end
    local function pop() scope_stack[#scope_stack] = nil end
    local function bind_func(name, fn_node)
        scope_stack[#scope_stack][name] = fn_node
    end
    local function lookup_func(name)
        for i = #scope_stack, 1, -1 do
            if scope_stack[i][name] ~= nil then
                return scope_stack[i][name]
            end
        end
        return nil
    end

    local rw_expr, rw_stmt, rw_block

    rw_expr = function(e)
        if not e then return e end
        local t = e.type
        if t == 'name' then
            if e.value == 'KIRI_OBFUSCATED' then
                return { type = 'true', _macro = true }
            end
            return e
        elseif t == 'paren' then
            e.inner = rw_expr(e.inner)
            if e.inner._macro and (e.inner.type == 'true' or e.inner.type == 'false') then
                return e.inner
            end
            return e
        elseif t == 'unop' then
            e.a = rw_expr(e.a)
            if e.op == 'not' and e.a and e.a._macro then
                if e.a.type == 'true' then
                    return { type = 'false', _macro = true }
                elseif e.a.type == 'false' then
                    return { type = 'true', _macro = true }
                end
            end
            return e
        elseif t == 'binop' then
            e.a = rw_expr(e.a)
            e.b = rw_expr(e.b)
            return e
        elseif t == 'index' then
            e.obj = rw_expr(e.obj)
            e.key = rw_expr(e.key)
            return e
        elseif t == 'table' then
            for _, f in ipairs(e.fields) do
                if f.kind == 'hash' then f.key = rw_expr(f.key) end
                f.val = rw_expr(f.val)
            end
            return e
        elseif t == 'func' then
            push()
            for _, p in ipairs(e.params) do
                if p ~= '...' then bind_func(p, false) end
            end
            rw_block(e.body)
            pop()
            return e
        elseif t == 'mcall' then
            e.obj = rw_expr(e.obj)
            for i = 1, #e.args do e.args[i] = rw_expr(e.args[i]) end
            return e
        elseif t == 'call' then
            if e.fn and e.fn.type == 'name' then
                local mname = e.fn.value
                if mname == 'KIRI_NO_VIRTUALIZE' or mname == 'KIRI_JIT' then
                    if #e.args >= 1 then
                        local arg = rw_expr(e.args[1])
                        if arg.type == 'func' then
                            mark_fast_recursive(arg)
                        elseif arg.type == 'name' then
                            local bound = lookup_func(arg.value)
                            if bound and bound.type == 'func' then
                                mark_fast_recursive(bound)
                            end
                        end
                        return arg
                    end
                    return { type = 'nil' }
                elseif mname == 'KIRI_VIRTUALIZE' then
                    if #e.args >= 1 then
                        local arg = rw_expr(e.args[1])
                        if arg.type == 'func' then
                            mark_virt_recursive(arg)
                        elseif arg.type == 'name' then
                            local bound = lookup_func(arg.value)
                            if bound and bound.type == 'func' then
                                mark_virt_recursive(bound)
                            end
                        end
                        return arg
                    end
                    return { type = 'nil' }
                elseif mname == 'KIRI_CRASH' then
                    return { type = 'crash' }
                elseif mname == 'KIRI_ENCSTR' then
                    if #e.args >= 1 then
                        local arg = rw_expr(e.args[1])
                        if arg.type == 'str' then
                            return encode_string_ast(arg.value)
                        end
                        return arg
                    end
                    return S('')
                elseif mname == 'KIRI_ENCNUM' then
                    if #e.args >= 1 then
                        local arg = rw_expr(e.args[1])
                        local num_val = extract_number(arg)
                        if num_val ~= nil then
                            local enc_num = encode_number_ast(num_val)
                            if enc_num then return enc_num end
                        end
                        return arg
                    end
                    return N(0)
                elseif mname == 'KIRI_SPLIT_VAL' then
                    if #e.args >= 1 then
                        local arg = rw_expr(e.args[1])
                        return build_split_val_expr(arg)
                    end
                    return N(0)
                elseif mname == 'KIRI_ANTI_HOOK' then
                    if #e.args >= 1 then
                        local arg = rw_expr(e.args[1])
                        local check_c = true
                        if #e.args >= 2 and e.args[2].type == 'false' then
                            check_c = false
                        end
                        return build_antihook_expr(arg, check_c)
                    end
                    return { type = 'nil' }
                elseif mname == 'KIRI_CHECK_PLACE' then
                    local ids = {}
                    for i = 1, #e.args do ids[i] = rw_expr(e.args[i]) end
                    return build_check_prop_expr('PlaceId', ids)
                elseif mname == 'KIRI_CHECK_GAME' then
                    local ids = {}
                    for i = 1, #e.args do ids[i] = rw_expr(e.args[i]) end
                    return build_check_prop_expr('GameId', ids)
                elseif mname == 'KIRI_JUNK' then
                    return { type = 'nil', _macro_junk = true }
                elseif mname == 'KIRI_DEBUG' or mname == 'KIRI_DEBUG_ONLY' then
                    return { type = 'nil', _macro_strip = true }
                elseif mname == 'KIRI_BUILD_ID' then
                    return S(build_id)
                elseif mname == 'KIRI_TIMESTAMP' then
                    return S(build_ts)
                end
            end
            e.fn = rw_expr(e.fn)
            for i = 1, #e.args do e.args[i] = rw_expr(e.args[i]) end
            return e
        end
        return e
    end

    rw_stmt = function(s)
        if is_macro_stub_stmt(s) then
            return nil
        end
        local t = s.type
        if t == 'local' then
            for i = 1, #s.exprs do s.exprs[i] = rw_expr(s.exprs[i]) end
            for i, nm in ipairs(s.names) do
                local val = s.exprs[i]
                bind_func(nm, (val and val.type == 'func') and val or false)
            end
            return s
        elseif t == 'assign' then
            for i = 1, #s.targets do s.targets[i] = rw_expr(s.targets[i]) end
            for i = 1, #s.exprs do s.exprs[i] = rw_expr(s.exprs[i]) end
            for i, tg in ipairs(s.targets) do
                if tg.type == 'name' then
                    local val = s.exprs[i]
                    bind_func(tg.value, (val and val.type == 'func') and val or false)
                end
            end
            return s
        elseif t == 'call_stmt' then
            local unwrapped = rw_expr(s.expr)
            if unwrapped.type == 'crash' then
                return { type = 'crash' }
            elseif unwrapped._macro_junk then
                return make_junk_stmt()
            elseif unwrapped._macro_strip then
                return nil
            elseif unwrapped.type == 'call' or unwrapped.type == 'mcall' then
                s.expr = unwrapped
                return s
            else
                return nil
            end
        elseif t == 'return' then
            for i = 1, #s.exprs do s.exprs[i] = rw_expr(s.exprs[i]) end
            return s
        elseif t == 'if' then
            local new_conds = {}
            local new_blocks = {}
            local new_else = s.else_block
            local forced_taken = false
            for i = 1, #s.conds do
                local c = rw_expr(s.conds[i])
                if c._macro and c.type == 'false' then
                    -- drop compile-time false branch
                elseif c._macro and c.type == 'true' then
                    push(); rw_block(s.blocks[i]); pop()
                    if #new_conds == 0 then
                        return { type = 'do', body = s.blocks[i] }
                    else
                        new_else = s.blocks[i]
                        forced_taken = true
                        break
                    end
                else
                    push(); rw_block(s.blocks[i]); pop()
                    new_conds[#new_conds + 1] = c
                    new_blocks[#new_blocks + 1] = s.blocks[i]
                end
            end
            if new_else and not forced_taken then
                push(); rw_block(new_else); pop()
            elseif not forced_taken then
                new_else = nil
            end
            if #new_conds == 0 then
                if new_else then
                    return { type = 'do', body = new_else }
                end
                return nil
            end
            s.conds = new_conds
            s.blocks = new_blocks
            s.else_block = new_else
            return s
        elseif t == 'while' then
            s.cond = rw_expr(s.cond)
            push(); rw_block(s.body); pop()
            return s
        elseif t == 'repeat' then
            push(); rw_block(s.body); s.cond = rw_expr(s.cond); pop()
            return s
        elseif t == 'fornum' then
            s.init = rw_expr(s.init); s.limit = rw_expr(s.limit)
            if s.step then s.step = rw_expr(s.step) end
            push(); bind_func(s.name, false); rw_block(s.body); pop()
            return s
        elseif t == 'forgen' then
            for i = 1, #s.exprs do s.exprs[i] = rw_expr(s.exprs[i]) end
            push()
            for _, nm in ipairs(s.names) do bind_func(nm, false) end
            rw_block(s.body)
            pop()
            return s
        elseif t == 'do' then
            push(); rw_block(s.body); pop()
            return s
        elseif t == 'funcdecl' then
            if s.is_local and s.target and s.target.type == 'name' then
                bind_func(s.target.value, s.body)
            elseif not s.is_local and s.target then
                s.target = rw_expr(s.target)
                if s.target.type == 'name' then
                    bind_func(s.target.value, s.body)
                end
            end
            if s.body then s.body = rw_expr(s.body) end
            return s
        end
        return s
    end

    rw_block = function(blk)
        if not blk or not blk.stmts then return end
        local out = {}
        for _, s in ipairs(blk.stmts) do
            local ns = rw_stmt(s)
            if ns then out[#out + 1] = ns end
        end
        blk.stmts = out
    end

    push()
    rw_block(ast)
    pop()
end

return M
