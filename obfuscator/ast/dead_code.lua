
local C      = require('obfuscator.ast.common')
local rnd_id = C.rnd_id
local N, S, ID, FLS     = C.N, C.S, C.ID, C.FLS
local BINOP, ASSIGN, LOCAL, BLOCK, IF = C.BINOP, C.ASSIGN, C.LOCAL, C.BLOCK, C.IF

local UNOP   = C.UNOP

local M = {}

local DEAD_VARIANTS = 4

local function rand_str(len)
    local chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    local t = {}
    for i = 1, len do
        local idx = math.random(1, #chars)
        t[i] = chars:sub(idx, idx)
    end
    return table.concat(t)
end

local function make_opaque_false()
    local form = math.random(4)
    if form == 1 then
        -- #{} > k (always false for k >= 0; zero global dependency)
        return BINOP('>', UNOP('#', {type='table', fields={}}), N(math.random(0, 7)))
    elseif form == 2 then
        -- #long_str < #short_str (always false)
        local s1 = rand_str(math.random(5, 9))
        local s2 = rand_str(math.random(1, 3))
        return BINOP('<', UNOP('#', S(s1)), UNOP('#', S(s2)))
    elseif form == 3 then
        -- (a * a + b) < 0 (always false for integers a, b > 0)
        local a = math.random(3, 97)
        local b = math.random(1, 50)
        return BINOP('<', BINOP('+', BINOP('*', N(a), N(a)), N(b)), N(0))
    else
        -- not (#{} == 0) (always false)
        return UNOP('not', BINOP('==', UNOP('#', {type='table', fields={}}), N(0)))
    end
end

local function make_opaque_true()
    local form = math.random(4)
    if form == 1 then
        -- #{} == 0 (always true; zero global dependency)
        return BINOP('==', UNOP('#', {type='table', fields={}}), N(0))
    elseif form == 2 then
        -- #long_str > #short_str (always true)
        local s1 = rand_str(math.random(5, 9))
        local s2 = rand_str(math.random(1, 3))
        return BINOP('>', UNOP('#', S(s1)), UNOP('#', S(s2)))
    elseif form == 3 then
        -- (a * a + b) > 0 (always true for integers a, b > 0)
        local a = math.random(3, 97)
        local b = math.random(1, 50)
        return BINOP('>', BINOP('+', BINOP('*', N(a), N(a)), N(b)), N(0))
    else
        -- not (#{} > k) (always true for k >= 0)
        return UNOP('not', BINOP('>', UNOP('#', {type='table', fields={}}), N(math.random(0, 7))))
    end
end

local function make_dead_body()
    local variant = math.random(DEAD_VARIANTS)
    if variant == 2 then
        local A = rnd_id(); local B = rnd_id(); local C_ = rnd_id()
        local v1 = math.random(100, 999)
        local v2 = math.random(2, 9)
        local v3 = math.random(10, 99)
        return BLOCK({
            LOCAL({ A, B, C_ }, { N(v1), N(v2), N(v3) }),
            ASSIGN({ ID(A) },   { BINOP('*', ID(A), ID(B)) }),
            ASSIGN({ ID(C_) },  { BINOP('-', ID(A), BINOP('+', ID(B), ID(C_))) }),
            ASSIGN({ ID(B) },   { BINOP('..', S(rand_str(3)), BINOP('..', S(rand_str(3)), S(rand_str(3)))) }),
        })
    elseif variant == 3 then
        local A = rnd_id(); local B = rnd_id()
        local s1 = tostring(math.random(1000, 9999))
        local s2 = tostring(math.random(1000, 9999))
        return BLOCK({
            LOCAL({ A }, { BINOP('..', S(s1), S(s2)) }),
            ASSIGN({ ID(A) }, { BINOP('..', ID(A), S("_")) }),
            LOCAL({ B }, { BINOP('..', S("_"), ID(A)) }),
        })
    elseif variant == 4 then
        local A = rnd_id(); local B = rnd_id(); local C_ = rnd_id()
        local v1 = math.random(200, 9999)
        local v2 = math.random(2, 8)
        local v3 = math.random(1, 99)
        return BLOCK({
            LOCAL({ A, B }, { N(v1), N(v2) }),
            ASSIGN({ ID(A) },  { BINOP('/', ID(A), ID(B)) }),
            LOCAL({ C_ }, { BINOP('-', ID(A), N(v3)) }),
            ASSIGN({ ID(C_) }, { BINOP('+', ID(C_), ID(B)) }),
        })
    else
        local A     = rnd_id()
        local B     = rnd_id()
        local seed  = math.random(2000, 9000)
        local delta = math.random(4, 29)
        return BLOCK({
            LOCAL({ A, B }, { N(seed), N(seed - delta) }),
            ASSIGN({ ID(A) }, { BINOP('+', ID(A), ID(B)) }),
            ASSIGN({ ID(B) }, { BINOP('..', S(rand_str(4)), S(rand_str(4))) }),
        })
    end
end

local function make_dead_stmt()
    return IF({ make_opaque_false() }, { make_dead_body() }, nil)
end

local function is_wrappable(t)
    return t == 'assign' or t == 'call_stmt' or t == 'if'
        or t == 'while' or t == 'repeat' or t == 'fornum' or t == 'forgen'
end

local function inject_dead_code(ast)
    local wrap_budget = 24
    local dead_budget = 32
    local function decorate(block)
        if #block.stmts == 0 then return end
        for _, s in ipairs(block.stmts) do
            local t = s.type
            if t == 'if' then
                for _, b in ipairs(s.blocks) do decorate(b) end
                if s.else_block then decorate(s.else_block) end
            elseif t == 'while' or t == 'repeat' or t == 'do' then
                decorate(s.body)
            elseif t == 'fornum' or t == 'forgen' then
                decorate(s.body)
            elseif t == 'funcdecl' and s.body and s.body.body then
                decorate(s.body.body)
            end
        end
        if #block.stmts < 2 then return end
        local wraps = 0
        for i = 1, #block.stmts do
            if wrap_budget <= 0 or wraps >= 2 then break end
            local s = block.stmts[i]
            if is_wrappable(s.type) and math.random(100) <= 20 then
                block.stmts[i] = IF({ make_opaque_true() }, { BLOCK({ s }) }, make_dead_body())
                wraps = wraps + 1
                wrap_budget = wrap_budget - 1
            end
        end
        if dead_budget > 0 then
            local pos = math.random(1, #block.stmts)
            table.insert(block.stmts, pos, make_dead_stmt())
            dead_budget = dead_budget - 1
        end
    end
    decorate(ast)
end

function M.apply(ast)
    inject_dead_code(ast)
end

return M
