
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

local function fracture_exprs(ast, only_forced)
    local rw_expr, rw_stmt, rw_block
    local fracture_budget = 120

    rw_expr = function(e, in_forced)
        local active = in_forced or not only_forced
        local t = e.type
        if t == 'binop' then
            rw_expr(e.a, in_forced); rw_expr(e.b, in_forced)
            if active and (in_forced or fracture_budget > 0) and (e.op == '+' or e.op == '-') and math.random(3) == 1
                    and is_numeric_expr(e.a) and is_numeric_expr(e.b) then
                if not in_forced then fracture_budget = fracture_budget - 1 end
                local pad = math.random(2, 31)
                if e.op == '+' then
                    e.a = BINOP('+', e.a, N(pad))
                    e.b = BINOP('-', e.b, N(pad))
                else
                    e.a = BINOP('+', e.a, N(pad))
                    e.b = BINOP('+', e.b, N(pad))
                end
            elseif active and (in_forced or fracture_budget > 0) and e.op == '*' and math.random(4) == 1
                    and is_numeric_expr(e.a) and is_numeric_expr(e.b) then
                if not in_forced then fracture_budget = fracture_budget - 1 end
                local pad        = math.random(1, 15)
                local minuend    = BINOP('*', e.a, BINOP('+', e.b, N(pad)))
                local subtrahend = BINOP('*', e.a, N(pad))
                e.type = 'binop'; e.op = '-'
                e.a    = minuend; e.b  = subtrahend
            end
        elseif active and t == 'num' and (in_forced or fracture_budget > 0) and math.random(in_forced and 2 or 5) == 1
                and type(e.value) == 'number' and e.value == e.value
                and math.abs(e.value) >= 2 and math.abs(e.value) <= 10000000 and math.floor(e.value) == e.value then
            if not in_forced then fracture_budget = fracture_budget - 1 end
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
            rw_expr(e.inner, in_forced)
        elseif t == 'unop' then
            rw_expr(e.a, in_forced)
        elseif t == 'index' then
            rw_expr(e.obj, in_forced); rw_expr(e.key, in_forced)
        elseif t == 'call' then
            rw_expr(e.fn, in_forced)
            for _, a in ipairs(e.args) do rw_expr(a, in_forced) end
        elseif t == 'mcall' then
            rw_expr(e.obj, in_forced)
            for _, a in ipairs(e.args) do rw_expr(a, in_forced) end
        elseif t == 'table' then
            for _, f in ipairs(e.fields) do
                if f.kind == 'hash' then rw_expr(f.key, in_forced) end
                rw_expr(f.val, in_forced)
            end
        elseif t == 'func' then
            if not e.fast then rw_block(e.body, in_forced or e.force_virt) end
        end
    end

    local function rw_cond(e, in_forced)
        rw_expr(e, in_forced)
        local active = in_forced or not only_forced
        if active and e.type == 'binop' then
            local neg = NEG_CMP[e.op]
            if neg and math.random(4) == 1 then
                return UNOP('not', BINOP(neg, e.a, e.b))
            end
        end
        return e
    end

    rw_stmt = function(s, in_forced)
        local t = s.type
        if t == 'local' then
            for _, e in ipairs(s.exprs) do rw_expr(e, in_forced) end
        elseif t == 'assign' then
            for _, e in ipairs(s.targets) do rw_expr(e, in_forced) end
            for _, e in ipairs(s.exprs)   do rw_expr(e, in_forced) end
        elseif t == 'call_stmt' then
            rw_expr(s.expr, in_forced)
        elseif t == 'return' then
            for _, e in ipairs(s.exprs) do rw_expr(e, in_forced) end
        elseif t == 'if' then
            for i = 1, #s.conds do
                s.conds[i] = rw_cond(s.conds[i], in_forced)
                rw_block(s.blocks[i], in_forced)
            end
            if s.else_block then rw_block(s.else_block, in_forced) end
        elseif t == 'while' then
            s.cond = rw_cond(s.cond, in_forced)
            rw_block(s.body, in_forced)
        elseif t == 'repeat' then
            rw_block(s.body, in_forced)
            s.cond = rw_cond(s.cond, in_forced)
        elseif t == 'fornum' then
            rw_expr(s.init, in_forced); rw_expr(s.limit, in_forced)
            if s.step then rw_expr(s.step, in_forced) end
            rw_block(s.body, in_forced)
        elseif t == 'forgen' then
            for _, e in ipairs(s.exprs) do rw_expr(e, in_forced) end
            rw_block(s.body, in_forced)
        elseif t == 'do' then
            rw_block(s.body, in_forced)
        elseif t == 'funcdecl' then
            if s.body and not s.body.fast then rw_expr(s.body, in_forced or s.body.force_virt) end
        end
    end

    rw_block = function(block, in_forced)
        for _, s in ipairs(block.stmts) do rw_stmt(s, in_forced) end
    end

    rw_block(ast, false)
end

function M.apply(ast, only_forced)
    fracture_exprs(ast, only_forced)
end

return M
