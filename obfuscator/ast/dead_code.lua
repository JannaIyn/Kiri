
local C      = require('obfuscator.ast.common')
local rnd_id = C.rnd_id
local N, S, ID, FLS     = C.N, C.S, C.ID, C.FLS
local BINOP, ASSIGN, LOCAL, BLOCK, IF = C.BINOP, C.ASSIGN, C.LOCAL, C.BLOCK, C.IF

local M = {}

local DEAD_VARIANTS = 4

local function make_dead_stmt()
    local variant = math.random(DEAD_VARIANTS)
    if variant == 2 then
        local A = rnd_id(); local B = rnd_id(); local C_ = rnd_id()
        local v1 = math.random(100, 999)
        local v2 = math.random(2, 9)
        local v3 = math.random(10, 99)
        return IF(
            { FLS() },
            { BLOCK({
                LOCAL({ A, B, C_ }, { N(v1), N(v2), N(v3) }),
                ASSIGN({ ID(A) },   { BINOP('*', ID(A), ID(B)) }),
                ASSIGN({ ID(C_) },  { BINOP('-', ID(A), BINOP('+', ID(B), ID(C_))) }),
                ASSIGN({ ID(B) },   { BINOP('..', S("x"), BINOP('..', S("y"), S("z"))) }),
            }) },
            nil
        )
    elseif variant == 3 then
        local A = rnd_id(); local B = rnd_id()
        local s1 = tostring(math.random(1000, 9999))
        local s2 = tostring(math.random(1000, 9999))
        return IF(
            { FLS() },
            { BLOCK({
                LOCAL({ A }, { BINOP('..', S(s1), S(s2)) }),
                ASSIGN({ ID(A) }, { BINOP('..', ID(A), S("_")) }),
                LOCAL({ B }, { BINOP('..', S("_"), ID(A)) }),
            }) },
            nil
        )
    elseif variant == 4 then
        local A = rnd_id(); local B = rnd_id(); local C_ = rnd_id()
        local v1 = math.random(200, 9999)
        local v2 = math.random(2, 8)
        local v3 = math.random(1, 99)
        return IF(
            { FLS() },
            { BLOCK({
                LOCAL({ A, B }, { N(v1), N(v2) }),
                ASSIGN({ ID(A) },  { BINOP('/', ID(A), ID(B)) }),
                LOCAL({ C_ }, { BINOP('-', ID(A), N(v3)) }),
                ASSIGN({ ID(C_) }, { BINOP('+', ID(C_), ID(B)) }),
            }) },
            nil
        )
    else
        local A     = rnd_id()
        local B     = rnd_id()
        local seed  = math.random(2000, 9000)
        local delta = math.random(4, 29)
        return IF(
            { FLS() },
            { BLOCK({
                LOCAL({ A, B }, { N(seed), N(seed - delta) }),
                ASSIGN({ ID(A) }, { BINOP('+', ID(A), ID(B)) }),
                ASSIGN({ ID(B) }, { BINOP('..', S("_"), S("_")) }),
            }) },
            nil
        )
    end
end

local function inject_dead_code(ast)
    local function decorate(block)
        if #block.stmts == 0 then return end
        table.insert(block.stmts, 1, make_dead_stmt())
        for i = 2, #block.stmts do
            local s = block.stmts[i]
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
    end
    decorate(ast)
end

function M.apply(ast)
    inject_dead_code(ast)
end

return M
