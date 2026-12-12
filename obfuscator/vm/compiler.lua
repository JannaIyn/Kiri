
local OP = require('obfuscator.vm.source').OP

local M = {}

local function new_ctx(parent, is_vararg)
    return {
        proto = {k = {}, p = {}, c = {}, np = 0, va = is_vararg or false},
        k_map = {},
        scopes = {{}},
        next_slot = 1,
        upvals = {},        -- list of {name=..., kind=0|1, idx=...}
        upval_map = {},     -- name -> upvals index
        parent = parent,
        loop_breaks = {},   -- stack of arrays; each array holds pc indices of JMPs to patch
        loop_continues = {},-- parallel stack for Luau `continue`; patched to the loop's
    }
end

local function add_const(ctx, v)
    if v == nil then error("nil cannot be a constant") end
    local key = type(v) .. ":" .. tostring(v)
    local idx = ctx.k_map[key]
    if idx then return idx end
    ctx.proto.k[#ctx.proto.k + 1] = v
    idx = #ctx.proto.k
    ctx.k_map[key] = idx
    return idx
end

local function emit(ctx, op, a, b, c)
    local ins = {op}
    if a ~= nil then ins[2] = a end
    if b ~= nil then ins[3] = b end
    if c ~= nil then ins[4] = c end
    ctx.proto.c[#ctx.proto.c + 1] = ins
    return #ctx.proto.c
end

local function pc(ctx) return #ctx.proto.c end

local function patch_jump(ctx, pc_idx, target_pc)
    local offset = target_pc - pc_idx
    ctx.proto.c[pc_idx][2] = offset
end

local function enter_scope(ctx)
    ctx.scopes[#ctx.scopes + 1] = {}
end

local function exit_scope(ctx)
    ctx.scopes[#ctx.scopes] = nil
end

local function declare_local(ctx, name)
    local slot = ctx.next_slot
    ctx.next_slot = ctx.next_slot + 1
    ctx.scopes[#ctx.scopes][name] = slot
    return slot
end

local function find_local(ctx, name)
    for i = #ctx.scopes, 1, -1 do
        local s = ctx.scopes[i][name]
        if s then return s end
    end
    return nil
end

local function resolve_name(ctx, name)
    local slot = find_local(ctx, name)
    if slot then return 'local', slot end
    if not ctx.parent then return 'global', name end
    local kind, val = resolve_name(ctx.parent, name)
    if kind == 'local' then
        if ctx.upval_map[name] then
            return 'upval', ctx.upval_map[name]
        end
        local upv = {name = name, kind = 0, idx = val}
        ctx.upvals[#ctx.upvals + 1] = upv
        ctx.upval_map[name] = #ctx.upvals
        return 'upval', #ctx.upvals
    elseif kind == 'upval' then
        if ctx.upval_map[name] then
            return 'upval', ctx.upval_map[name]
        end
        local upv = {name = name, kind = 1, idx = val}
        ctx.upvals[#ctx.upvals + 1] = upv
        ctx.upval_map[name] = #ctx.upvals
        return 'upval', #ctx.upvals
    else
        return 'global', name
    end
end

local compile_expr, compile_stmt, compile_block, compile_func
local compile_args_for_call, emit_mcall

function compile_expr(ctx, e)
    local t = e.type
    if t == 'nil' then emit(ctx, OP.LOADNIL)
    elseif t == 'crash' then emit(ctx, OP.CRASH); emit(ctx, OP.LOADNIL)
    elseif t == 'true' then emit(ctx, OP.LOADBOOL, 1)
    elseif t == 'false' then emit(ctx, OP.LOADBOOL, 0)
    elseif t == 'num' or t == 'str' then
        emit(ctx, OP.LOADK, add_const(ctx, e.value))
    elseif t == 'vararg' then
        emit(ctx, OP.LOADVARARG, 1)   -- single value: take first vararg
    elseif t == 'name' then
        local kind, val = resolve_name(ctx, e.value)
        if kind == 'local' then emit(ctx, OP.GETLOCAL, val)
        elseif kind == 'upval' then emit(ctx, OP.GETUPVAL, val)
        else emit(ctx, OP.GETGLOBAL, add_const(ctx, val)) end
    elseif t == 'paren' then
        compile_expr(ctx, e.inner)   -- single value (multi-return truncated)
    elseif t == 'index' then
        compile_expr(ctx, e.obj)
        compile_expr(ctx, e.key)
        emit(ctx, OP.GETTABLE)
    elseif t == 'binop' then
        if e.op == 'and' then
            compile_expr(ctx, e.a)
            local jmp = emit(ctx, OP.JMPF_NP, 0)   -- if false, skip RHS, leave LHS
            compile_expr(ctx, e.b)
            patch_jump(ctx, jmp, pc(ctx))
        elseif e.op == 'or' then
            compile_expr(ctx, e.a)
            local jmp = emit(ctx, OP.JMPT_NP, 0)
            compile_expr(ctx, e.b)
            patch_jump(ctx, jmp, pc(ctx))
        elseif e.op == '..' then
            local parts = {}
            local function flatten(x)
                if x.type == 'binop' and x.op == '..' then
                    flatten(x.a); flatten(x.b)
                else parts[#parts+1] = x end
            end
            flatten(e)
            for _, p in ipairs(parts) do compile_expr(ctx, p) end
            emit(ctx, OP.CONCAT, #parts)
        else
            compile_expr(ctx, e.a)
            compile_expr(ctx, e.b)
            local opmap = {
                ['+']=OP.ADD, ['-']=OP.SUB, ['*']=OP.MUL, ['/']=OP.DIV,
                ['%']=OP.MOD, ['^']=OP.POW,
                ['==']=OP.EQ, ['~=']=OP.NEQ,
                ['<']=OP.LT, ['<=']=OP.LE, ['>']=OP.GT, ['>=']=OP.GE,
            }
            local op = opmap[e.op]
            if not op then error("unknown binop: " .. tostring(e.op)) end
            emit(ctx, op)
        end
    elseif t == 'unop' then
        compile_expr(ctx, e.a)
        if e.op == '-' then emit(ctx, OP.UNM)
        elseif e.op == '#' then emit(ctx, OP.LEN)
        elseif e.op == 'not' then emit(ctx, OP.NOT)
        else error("unknown unop: " .. tostring(e.op)) end
    elseif t == 'table' then
        emit(ctx, OP.NEWTABLE)
        local array_idx = 1
        local i = 1
        local n_fields = #e.fields
        while i <= n_fields do
            local f = e.fields[i]
            if f.kind == 'hash' then
                emit(ctx, OP.DUP)             -- dup table
                compile_expr(ctx, f.key)
                compile_expr(ctx, f.val)
                emit(ctx, OP.SETTABLE)
                i = i + 1
            else
                local run_start = i
                while i <= n_fields and e.fields[i].kind == 'array' do i = i + 1 end
                local run_end = i - 1
                local count = run_end - run_start + 1
                local last = e.fields[run_end].val
                local last_is_spread = (last.type == 'call' or last.type == 'mcall' or last.type == 'vararg')
                if last_is_spread and i > n_fields then
                    for j = run_start, run_end - 1 do
                        compile_expr(ctx, e.fields[j].val)
                    end
                    if run_end > run_start then
                        emit(ctx, OP.SETLIST, run_end - run_start, array_idx)
                        array_idx = array_idx + (run_end - run_start)
                    end
                    emit(ctx, OP.DUP)
                    emit(ctx, OP.MARK)
                    if last.type == 'vararg' then
                        emit(ctx, OP.LOADVARARG, -1)
                    elseif last.type == 'call' then
                        compile_expr(ctx, last.fn)
                        local n = compile_args_for_call(ctx, last.args)
                        emit(ctx, OP.CALL, n, -1)
                    elseif last.type == 'mcall' then
                        emit_mcall(ctx, last, -1)
                    end
                    emit(ctx, OP.SETLIST_MULTI, array_idx)
                else
                    for j = run_start, run_end do
                        compile_expr(ctx, e.fields[j].val)
                    end
                    emit(ctx, OP.SETLIST, count, array_idx)
                    array_idx = array_idx + count
                end
            end
        end
    elseif t == 'call' then
        compile_expr(ctx, e.fn)
        for _, a in ipairs(e.args) do compile_expr(ctx, a) end
        emit(ctx, OP.CALL, #e.args, 1)   -- single value
    elseif t == 'mcall' then
        compile_expr(ctx, e.obj)
        emit(ctx, OP.LOADK, add_const(ctx, e.method))
        emit(ctx, OP.SELF)
        for _, a in ipairs(e.args) do compile_expr(ctx, a) end
        emit(ctx, OP.CALL, #e.args + 1, 1)
    elseif t == 'func' then
        local proto_idx = compile_func(ctx, e)
        error("compile_expr 'func' should be handled via compile_func wrapper")
    else
        error("compile_expr: unknown type: " .. tostring(t))
    end
end

function compile_func(parent_ctx, fexpr)
    local ctx = new_ctx(parent_ctx, fexpr.is_vararg)
    for _, pname in ipairs(fexpr.params) do
        local slot = declare_local(ctx, pname)
        ctx.proto.np = ctx.proto.np + 1
    end
    compile_block(ctx, fexpr.body)
    local last = ctx.proto.c[#ctx.proto.c]
    if not last or last[1] ~= OP.RETURN then
        emit(ctx, OP.RETURN, 0)
    end
    local proto = ctx.proto
    if fexpr.fast then proto.fast = true end
    if fexpr.force_virt then proto.force_virt = true end
    parent_ctx.proto.p[#parent_ctx.proto.p + 1] = proto
    local proto_idx = #parent_ctx.proto.p
    local desc = {}
    for i, upv in ipairs(ctx.upvals) do
        desc[i] = {upv.kind, upv.idx}
    end
    return proto_idx, desc
end

local raw_compile_expr = compile_expr
function compile_expr(ctx, e)
    if e.type == 'func' then
        local proto_idx, desc = compile_func(ctx, e)
        emit(ctx, OP.CLOSURE, proto_idx, desc)
    else
        raw_compile_expr(ctx, e)
    end
end

local function compile_expr_multi(ctx, e)
    if e.type == 'call' then
        emit(ctx, OP.MARK)
        compile_expr(ctx, e.fn)
        local n = compile_args_for_call(ctx, e.args)
        emit(ctx, OP.CALL, n, -1)
        return true
    elseif e.type == 'mcall' then
        emit(ctx, OP.MARK)
        emit_mcall(ctx, e, -1)
        return true
    elseif e.type == 'vararg' then
        emit(ctx, OP.MARK)
        emit(ctx, OP.LOADVARARG, -1)
        return true
    else
        compile_expr(ctx, e)
        return false
    end
end

local function compile_explist_to_n(ctx, exprs, n)
    if #exprs == 0 then
        for i = 1, n do emit(ctx, OP.LOADNIL) end
        return
    end
    for i = 1, #exprs - 1 do compile_expr(ctx, exprs[i]) end
    local pushed_so_far = #exprs - 1
    local need_more = n - pushed_so_far
    local last = exprs[#exprs]
    if need_more <= 0 then
        compile_expr(ctx, last)        -- single value
        local extra = (#exprs) - n
        if extra > 0 then emit(ctx, OP.POP, extra) end
    else
        if last.type == 'call' or last.type == 'mcall' or last.type == 'vararg' then
            local marked = compile_expr_multi(ctx, last)
            if marked then
                emit(ctx, OP.UNPACK_TO, need_more)
            else
                for i = 2, need_more do emit(ctx, OP.LOADNIL) end
            end
        else
            compile_expr(ctx, last)
            for i = 2, need_more do emit(ctx, OP.LOADNIL) end
        end
    end
end


function compile_args_for_call(ctx, exprs, skip_mark)
    if #exprs == 0 then
        if skip_mark then return -1 end  -- MARK already emitted; spread w/ 0 args
        return 0
    end
    local last = exprs[#exprs]
    local last_can_spread = (last.type == 'call' or last.type == 'mcall' or last.type == 'vararg')
    if not last_can_spread then
        if skip_mark then
            for _, a in ipairs(exprs) do compile_expr(ctx, a) end
            return -1
        end
        for _, a in ipairs(exprs) do compile_expr(ctx, a) end
        return #exprs
    end
    if not skip_mark then emit(ctx, OP.MARK) end
    for i = 1, #exprs - 1 do compile_expr(ctx, exprs[i]) end
    if last.type == 'vararg' then
        emit(ctx, OP.LOADVARARG, -1)
    elseif last.type == 'call' then
        compile_expr(ctx, last.fn)
        local n = compile_args_for_call(ctx, last.args)
        emit(ctx, OP.CALL, n, -1)
    elseif last.type == 'mcall' then
        emit_mcall(ctx, last, -1)
    end
    return -1
end

emit_mcall = function(ctx, e, nrets)
    local args = e.args
    local last = args[#args]
    local last_can_spread = last and (last.type == 'call' or last.type == 'mcall' or last.type == 'vararg')
    compile_expr(ctx, e.obj)
    if last_can_spread then
        emit(ctx, OP.MARK)                            -- mark at pos of obj
        emit(ctx, OP.LOADK, add_const(ctx, e.method)) -- push name (1 above mark)
        emit(ctx, OP.SELF)                            -- stack[mark]=method_fn, push self
        compile_args_for_call(ctx, args, true)        -- push args; skip own MARK
        emit(ctx, OP.CALL, -1, nrets)
    else
        emit(ctx, OP.LOADK, add_const(ctx, e.method))
        emit(ctx, OP.SELF)
        local n = compile_args_for_call(ctx, args)
        emit(ctx, OP.CALL, n + 1, nrets)
    end
end

local raw_ce2 = compile_expr
function compile_expr(ctx, e)
    if e.type == 'call' then
        compile_expr(ctx, e.fn)
        local n = compile_args_for_call(ctx, e.args)
        emit(ctx, OP.CALL, n, 1)
        return
    elseif e.type == 'mcall' then
        emit_mcall(ctx, e, 1)
        return
    end
    raw_ce2(ctx, e)
end

local function prepare_target(ctx, e)
    if e.type == 'name' then
        return  -- nothing to prepare
    elseif e.type == 'index' then
        compile_expr(ctx, e.obj)
        compile_expr(ctx, e.key)
    else
        error("invalid assignment target: " .. tostring(e.type))
    end
end

local function store_target(ctx, e)
    if e.type == 'name' then
        local kind, val = resolve_name(ctx, e.value)
        if kind == 'local' then emit(ctx, OP.SETLOCAL, val)
        elseif kind == 'upval' then emit(ctx, OP.SETUPVAL, val)
        else emit(ctx, OP.SETGLOBAL, add_const(ctx, val)) end
    elseif e.type == 'index' then
        emit(ctx, OP.SETTABLE)
    end
end

function compile_stmt(ctx, s)
    local t = s.type

    if t == 'local' then
        compile_explist_to_n(ctx, s.exprs, #s.names)
        local slots = {}
        for i = 1, #s.names do
            slots[i] = declare_local(ctx, s.names[i])
        end
        for i = #s.names, 1, -1 do
            emit(ctx, OP.NEWLOCAL, slots[i])
        end

    elseif t == 'assign' then
        local n = #s.targets
        compile_explist_to_n(ctx, s.exprs, n)
        local temps = {}
        for i = 1, n do
            temps[i] = ctx.next_slot
            ctx.next_slot = ctx.next_slot + 1
        end
        for i = n, 1, -1 do
            emit(ctx, OP.SETLOCAL, temps[i])
        end
        for i = 1, n do
            local tg = s.targets[i]
            if tg.type == 'name' then
                emit(ctx, OP.GETLOCAL, temps[i])
                local kind, val = resolve_name(ctx, tg.value)
                if kind == 'local' then emit(ctx, OP.SETLOCAL, val)
                elseif kind == 'upval' then emit(ctx, OP.SETUPVAL, val)
                else emit(ctx, OP.SETGLOBAL, add_const(ctx, val)) end
            else
                compile_expr(ctx, tg.obj)
                compile_expr(ctx, tg.key)
                emit(ctx, OP.GETLOCAL, temps[i])
                emit(ctx, OP.SETTABLE)
            end
        end

    elseif t == 'call_stmt' then
        local e = s.expr
        if e.type == 'call' then
            compile_expr(ctx, e.fn)
            local n = compile_args_for_call(ctx, e.args)
            emit(ctx, OP.CALL, n, 0)
        else  -- mcall
            emit_mcall(ctx, e, 0)
        end

    elseif t == 'if' then
        local end_jmps = {}
        for i = 1, #s.conds do
            compile_expr(ctx, s.conds[i])
            local jmp_false = emit(ctx, OP.JMPF, 0)
            enter_scope(ctx); compile_block(ctx, s.blocks[i]); exit_scope(ctx)
            end_jmps[#end_jmps + 1] = emit(ctx, OP.JMP, 0)
            patch_jump(ctx, jmp_false, pc(ctx))
        end
        if s.else_block then
            enter_scope(ctx); compile_block(ctx, s.else_block); exit_scope(ctx)
        end
        for _, j in ipairs(end_jmps) do patch_jump(ctx, j, pc(ctx)) end

    elseif t == 'while' then
        local loop_start = pc(ctx)
        compile_expr(ctx, s.cond)
        local jmp_exit = emit(ctx, OP.JMPF, 0)
        ctx.loop_breaks[#ctx.loop_breaks + 1] = {}
        ctx.loop_continues[#ctx.loop_continues + 1] = {}
        enter_scope(ctx); compile_block(ctx, s.body); exit_scope(ctx)
        for _, c2 in ipairs(ctx.loop_continues[#ctx.loop_continues]) do patch_jump(ctx, c2, pc(ctx)) end
        ctx.loop_continues[#ctx.loop_continues] = nil
        emit(ctx, OP.JMP, loop_start - pc(ctx) - 1)
        patch_jump(ctx, jmp_exit, pc(ctx))
        for _, b in ipairs(ctx.loop_breaks[#ctx.loop_breaks]) do patch_jump(ctx, b, pc(ctx)) end
        ctx.loop_breaks[#ctx.loop_breaks] = nil

    elseif t == 'repeat' then
        local loop_start = pc(ctx)
        ctx.loop_breaks[#ctx.loop_breaks + 1] = {}
        ctx.loop_continues[#ctx.loop_continues + 1] = {}
        enter_scope(ctx); compile_block(ctx, s.body)
        for _, c2 in ipairs(ctx.loop_continues[#ctx.loop_continues]) do patch_jump(ctx, c2, pc(ctx)) end
        ctx.loop_continues[#ctx.loop_continues] = nil
        compile_expr(ctx, s.cond)
        emit(ctx, OP.JMPF, loop_start - pc(ctx) - 1)
        exit_scope(ctx)
        for _, b in ipairs(ctx.loop_breaks[#ctx.loop_breaks]) do patch_jump(ctx, b, pc(ctx)) end
        ctx.loop_breaks[#ctx.loop_breaks] = nil

    elseif t == 'fornum' then
        compile_expr(ctx, s.init)
        compile_expr(ctx, s.limit)
        if s.step then compile_expr(ctx, s.step)
        else emit(ctx, OP.LOADK, add_const(ctx, 1)) end
        enter_scope(ctx)
        local base = ctx.next_slot
        ctx.next_slot = ctx.next_slot + 4
        ctx.scopes[#ctx.scopes][s.name] = base + 3
        local prep_pc = emit(ctx, OP.FORNUM_PREP, base, 0)
        local body_start = pc(ctx)        -- = prep_pc; first body instr at body_start+1
        ctx.loop_breaks[#ctx.loop_breaks + 1] = {}
        ctx.loop_continues[#ctx.loop_continues + 1] = {}
        compile_block(ctx, s.body)
        for _, c2 in ipairs(ctx.loop_continues[#ctx.loop_continues]) do patch_jump(ctx, c2, pc(ctx)) end
        ctx.loop_continues[#ctx.loop_continues] = nil
        local loop_pc = emit(ctx, OP.FORNUM_LOOP, base, 0)
        ctx.proto.c[prep_pc][3] = loop_pc - prep_pc - 1
        ctx.proto.c[loop_pc][3] = body_start - loop_pc
        for _, b in ipairs(ctx.loop_breaks[#ctx.loop_breaks]) do patch_jump(ctx, b, pc(ctx)) end
        ctx.loop_breaks[#ctx.loop_breaks] = nil
        exit_scope(ctx)

    elseif t == 'forgen' then
        local single_spread = (#s.exprs == 1) and (
            s.exprs[1].type == 'call' or
            s.exprs[1].type == 'mcall' or
            s.exprs[1].type == 'vararg')
        if #s.exprs == 1 and not single_spread then
            compile_expr(ctx, s.exprs[1])
            emit(ctx, OP.ITERWRAP)
        else
            compile_explist_to_n(ctx, s.exprs, 3)
        end
        enter_scope(ctx)
        local base = ctx.next_slot
        ctx.next_slot = ctx.next_slot + 3 + #s.names  -- 3 internal + n visible
        for i, name in ipairs(s.names) do
            ctx.scopes[#ctx.scopes][name] = base + 2 + i
        end
        emit(ctx, OP.SETLOCAL, base + 2)
        emit(ctx, OP.SETLOCAL, base + 1)
        emit(ctx, OP.SETLOCAL, base)
        local jmp_to_check = emit(ctx, OP.JMP, 0)
        local body_start = pc(ctx)        -- first body instr at body_start+1
        ctx.loop_breaks[#ctx.loop_breaks + 1] = {}
        ctx.loop_continues[#ctx.loop_continues + 1] = {}
        compile_block(ctx, s.body)
        for _, c2 in ipairs(ctx.loop_continues[#ctx.loop_continues]) do patch_jump(ctx, c2, pc(ctx)) end
        ctx.loop_continues[#ctx.loop_continues] = nil
        patch_jump(ctx, jmp_to_check, pc(ctx))
        local loop_pc = emit(ctx, OP.FORGEN_LOOP, base, #s.names, 0)
        ctx.proto.c[loop_pc][4] = body_start - loop_pc
        for _, b in ipairs(ctx.loop_breaks[#ctx.loop_breaks]) do patch_jump(ctx, b, pc(ctx)) end
        ctx.loop_breaks[#ctx.loop_breaks] = nil
        exit_scope(ctx)

    elseif t == 'funcdecl' then
        if s.is_local then
            local slot = declare_local(ctx, s.target.value)
            local proto_idx, desc = compile_func(ctx, s.body)
            emit(ctx, OP.CLOSURE, proto_idx, desc)
            emit(ctx, OP.SETLOCAL, slot)
        else
            local proto_idx, desc = compile_func(ctx, s.body)
            if s.target.type == 'name' then
                emit(ctx, OP.CLOSURE, proto_idx, desc)
                local kind, val = resolve_name(ctx, s.target.value)
                if kind == 'local' then emit(ctx, OP.SETLOCAL, val)
                elseif kind == 'upval' then emit(ctx, OP.SETUPVAL, val)
                else emit(ctx, OP.SETGLOBAL, add_const(ctx, val)) end
            else
                compile_expr(ctx, s.target.obj)
                compile_expr(ctx, s.target.key)
                emit(ctx, OP.CLOSURE, proto_idx, desc)
                emit(ctx, OP.SETTABLE)
            end
        end

    elseif t == 'return' then
        if #s.exprs == 0 then
            emit(ctx, OP.RETURN, 0)
        else
            local last = s.exprs[#s.exprs]
            local last_spreads = (last.type == 'call' or last.type == 'mcall' or last.type == 'vararg')
            if last_spreads then
                emit(ctx, OP.MARK)
                for i = 1, #s.exprs - 1 do compile_expr(ctx, s.exprs[i]) end
                if last.type == 'vararg' then emit(ctx, OP.LOADVARARG, -1)
                elseif last.type == 'call' then
                    compile_expr(ctx, last.fn)
                    local n = compile_args_for_call(ctx, last.args)
                    emit(ctx, OP.CALL, n, -1)
                else  -- mcall
                    emit_mcall(ctx, last, -1)
                end
                emit(ctx, OP.RETURN, -1)
            else
                for _, e in ipairs(s.exprs) do compile_expr(ctx, e) end
                emit(ctx, OP.RETURN, #s.exprs)
            end
        end

    elseif t == 'break' then
        if #ctx.loop_breaks == 0 then error("break outside loop") end
        local jmp = emit(ctx, OP.JMP, 0)
        local arr = ctx.loop_breaks[#ctx.loop_breaks]
        arr[#arr + 1] = jmp

    elseif t == 'continue' then
        if #ctx.loop_continues == 0 then error("continue outside loop") end
        local jmp = emit(ctx, OP.JMP, 0)
        local arr = ctx.loop_continues[#ctx.loop_continues]
        arr[#arr + 1] = jmp

    elseif t == 'do' then
        enter_scope(ctx); compile_block(ctx, s.body); exit_scope(ctx)

    elseif t == 'crash' then
        emit(ctx, OP.CRASH)

    else
        error("compile_stmt: unknown type: " .. t)
    end
end

function compile_block(ctx, blk)
    for _, s in ipairs(blk.stmts) do compile_stmt(ctx, s) end
end

function M.compile(ast)
    local ctx = new_ctx(nil, true)   -- main chunk is vararg
    compile_block(ctx, ast)
    local last = ctx.proto.c[#ctx.proto.c]
    if not last or last[1] ~= OP.RETURN then
        emit(ctx, OP.RETURN, 0)
    end
    return ctx.proto
end

return M
