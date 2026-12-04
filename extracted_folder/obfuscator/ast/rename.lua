
local C      = require('obfuscator.ast.common')
local rnd_id = C.rnd_id

local M = {}

local function rename_locals(ast)
    local scope_stack = {{}}

    local function push() scope_stack[#scope_stack + 1] = {} end
    local function pop()  scope_stack[#scope_stack] = nil     end

    local function decl(name)
        local id = rnd_id()
        scope_stack[#scope_stack][name] = id
        return id
    end

    local function look(name)
        for i = #scope_stack, 1, -1 do
            local v = scope_stack[i][name]
            if v then return v end
        end
        return nil
    end

    local rw_expr, rw_stmt, rw_block

    rw_expr = function(e)
        local t = e.type
        if t == 'name' then
            local new = look(e.value)
            if new then e.value = new end
        elseif t == 'paren' then
            rw_expr(e.inner)
        elseif t == 'binop' then
            rw_expr(e.a); rw_expr(e.b)
        elseif t == 'unop' then
            rw_expr(e.a)
        elseif t == 'index' then
            rw_expr(e.obj); rw_expr(e.key)
        elseif t == 'call' then
            rw_expr(e.fn)
            for _, a in ipairs(e.args) do rw_expr(a) end
        elseif t == 'mcall' then
            rw_expr(e.obj)
            for _, a in ipairs(e.args) do rw_expr(a) end
        elseif t == 'table' then
            for _, f in ipairs(e.fields) do
                if f.kind == 'hash' then rw_expr(f.key) end
                rw_expr(f.val)
            end
        elseif t == 'func' then
            push()
            for i, p in ipairs(e.params) do
                if p ~= '...' then e.params[i] = decl(p) end
            end
            rw_block(e.body)
            pop()
        end
    end

    rw_stmt = function(s)
        local t = s.type
        if t == 'local' then
            for _, e in ipairs(s.exprs) do rw_expr(e) end
            for i, n in ipairs(s.names) do s.names[i] = decl(n) end
        elseif t == 'assign' then
            for _, e in ipairs(s.targets) do rw_expr(e) end
            for _, e in ipairs(s.exprs)   do rw_expr(e) end
        elseif t == 'call_stmt' then
            rw_expr(s.expr)
        elseif t == 'return' then
            for _, e in ipairs(s.exprs) do rw_expr(e) end
        elseif t == 'if' then
            for i = 1, #s.conds do
                rw_expr(s.conds[i])
                push(); rw_block(s.blocks[i]); pop()
            end
            if s.else_block then push(); rw_block(s.else_block); pop() end
        elseif t == 'while' then
            rw_expr(s.cond)
            push(); rw_block(s.body); pop()
        elseif t == 'repeat' then
            push(); rw_block(s.body); rw_expr(s.cond); pop()
        elseif t == 'fornum' then
            rw_expr(s.init); rw_expr(s.limit)
            if s.step then rw_expr(s.step) end
            push(); s.name = decl(s.name); rw_block(s.body); pop()
        elseif t == 'forgen' then
            for _, e in ipairs(s.exprs) do rw_expr(e) end
            push()
            for i, n in ipairs(s.names) do s.names[i] = decl(n) end
            rw_block(s.body)
            pop()
        elseif t == 'do' then
            push(); rw_block(s.body); pop()
        elseif t == 'funcdecl' then
            if s.is_local and s.target and s.target.type == 'name' then
                s.target.value = decl(s.target.value)
            elseif not s.is_local and s.target then
                rw_expr(s.target)
            end
            if s.body then rw_expr(s.body) end
        end
    end

    rw_block = function(block)
        for _, s in ipairs(block.stmts) do rw_stmt(s) end
    end

    push()
    rw_block(ast)
    pop()
end

function M.apply(ast)
    rename_locals(ast)
end

return M
