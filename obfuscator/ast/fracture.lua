
local C      = require('obfuscator.ast.common')
local N, ID  = C.N, C.ID
local BINOP, UNOP = C.BINOP, C.UNOP

local M = {}

local NEG_CMP = {
    ['>']=  '<=', ['>=']= '<',
    ['<']= '>=',  ['<=']= '>',
    ['==']= '~=', ['~=']= '==',
}

local NUMERIC_BINOPS = {
    ['+']=true, ['-']=true, ['*']=true, ['/']=true,
    ['%']=true, ['^']=true, ['//']= true,
}

local function is_numeric_expr(e)
    if e.type == 'num' then return true end
    if e.type == 'unop' and e.op == '-' then return is_numeric_expr(e.a) end
    if e.type == 'paren' then return is_numeric_expr(e.inner) end
    if e.type == 'binop' then
        return NUMERIC_BINOPS[e.op]
            and is_numeric_expr(e.a) and is_numeric_expr(e.b)
    end
    return false
end

local function fracture_exprs(ast)
    local rw_expr, rw_stmt, rw_block
    local fracture_budget = 120

    rw_expr = function(e)
        local t = e.type
        if t == 'binop' then
            rw_expr(e.a); rw_expr(e.b)
            if fracture_budget > 0 and (e.op == '+' or e.op == '-') and math.random(3) == 1
                    and is_numeric_expr(e.a) and is_numeric_expr(e.b) then
                fracture_budget = fracture_budget - 1
                local pad = math.random(2, 31)
                if e.op == '+' then
                    e.a = BINOP('+', e.a, N(pad))
                    e.b = BINOP('-', e.b, N(pad))
                else
                    e.a = BINOP('+', e.a, N(pad))
                    e.b = BINOP('+', e.b, N(pad))
                end
            elseif fracture_budget > 0 and e.op == '*' and math.random(4) == 1
                    and is_numeric_expr(e.a) and is_numeric_expr(e.b) then
                fracture_budget = fracture_budget - 1
                local pad        = math.random(1, 15)
                local minuend    = BINOP('*', e.a, BINOP('+', e.b, N(pad)))
                local subtrahend = BINOP('*', e.a, N(pad))
                e.type = 'binop'; e.op = '-'
                e.a    = minuend; e.b  = subtrahend
            end
        elseif t == 'num' and fracture_budget > 0 and math.random(5) == 1
                and type(e.value) == 'number' and e.value == e.value
                and math.abs(e.value) >= 2 and math.abs(e.value) <= 10000000 and math.floor(e.value) == e.value then
            fracture_budget = fracture_budget - 1
            local v    = e.value
            local P    = math.random(3, 97)
            local mode = math.random(3)
            e.value = nil
            if mode == 1 then
                e.type = 'binop'; e.op = '-'
                e.a = BINOP('+', N(v), N(P))
                e.b = N(P)
            elseif mode == 2 then
                local Q = math.random(3, 97)
                e.type = 'binop'; e.op = '-'
                e.a = BINOP('+', BINOP('+', N(v), N(P)), N(Q))
                e.b = BINOP('+', N(P), N(Q))
            else
                local A = math.random(2, 13)
                local B = math.floor(v / A)
                local R = v - A * B
                e.type = 'binop'; e.op = '+'
                e.a = BINOP('*', N(A), N(B))
                e.b = N(R)
            end
        elseif t == 'paren' then
            rw_expr(e.inner)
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
            rw_block(e.body)
        end
    end

    local function rw_cond(e)
        rw_expr(e)
        if e.type == 'binop' then
            local neg = NEG_CMP[e.op]
            if neg and math.random(4) == 1 then
                return UNOP('not', BINOP(neg, e.a, e.b))
            end
        end
        return e
    end

    rw_stmt = function(s)
        local t = s.type
        if t == 'local' then
            for _, e in ipairs(s.exprs) do rw_expr(e) end
        elseif t == 'assign' then
            for _, e in ipairs(s.targets) do rw_expr(e) end
            for _, e in ipairs(s.exprs)   do rw_expr(e) end
        elseif t == 'call_stmt' then
            rw_expr(s.expr)
        elseif t == 'return' then
            for _, e in ipairs(s.exprs) do rw_expr(e) end
        elseif t == 'if' then
            for i = 1, #s.conds do
                s.conds[i] = rw_cond(s.conds[i])
                rw_block(s.blocks[i])
            end
            if s.else_block then rw_block(s.else_block) end
        elseif t == 'while' then
            s.cond = rw_cond(s.cond)
            rw_block(s.body)
        elseif t == 'repeat' then
            rw_block(s.body)
            s.cond = rw_cond(s.cond)
        elseif t == 'fornum' then
            rw_expr(s.init); rw_expr(s.limit)
            if s.step then rw_expr(s.step) end
            rw_block(s.body)
        elseif t == 'forgen' then
            for _, e in ipairs(s.exprs) do rw_expr(e) end
            rw_block(s.body)
        elseif t == 'do' then
            rw_block(s.body)
        elseif t == 'funcdecl' then
            if s.body then rw_expr(s.body) end
        end
    end

    rw_block = function(block)
        for _, s in ipairs(block.stmts) do rw_stmt(s) end
    end

    rw_block(ast)
end

function M.apply(ast)
    fracture_exprs(ast)
end

return M
