
local C      = require('obfuscator.ast.common')
local rnd_id = C.rnd_id
local N, ID, TRU                            = C.N, C.ID, C.TRU
local BINOP, ASSIGN, LOCAL, BLOCK, DO, WHILE, BREAK, IF =
      C.BINOP, C.ASSIGN, C.LOCAL, C.BLOCK, C.DO, C.WHILE, C.BREAK, C.IF

local M = {}

local function is_flattenable(stmts)
    local n = #stmts
    if n < 3 or n > 15 then return false end
    for i = 1, n do
        local t    = stmts[i].type
        local last = (i == n)
        if t ~= 'assign' and t ~= 'call_stmt' and t ~= 'local' and
           not (last and t == 'return') then
            return false
        end
    end
    return true
end

local function collect_local_names(stmts)
    local names = {}
    for _, s in ipairs(stmts) do
        if s.type == 'local' then
            for _, n in ipairs(s.names) do
                names[#names + 1] = n
            end
        end
    end
    return names
end

local function convert_locals(stmts)
    local out = {}
    for _, s in ipairs(stmts) do
        if s.type == 'local' then
            if #s.exprs > 0 then
                local targets = {}
                for _, name in ipairs(s.names) do
                    targets[#targets + 1] = ID(name)
                end
                out[#out + 1] = ASSIGN(targets, s.exprs)
            end
        else
            out[#out + 1] = s
        end
    end
    return out
end

local function flatten_blocks(ast)
    local rw_block

    rw_block = function(block)
        for _, s in ipairs(block.stmts) do
            local t = s.type
            if t == 'if' then
                for _, b in ipairs(s.blocks) do rw_block(b) end
                if s.else_block then rw_block(s.else_block) end
            elseif t == 'while' or t == 'repeat' or t == 'do' then
                rw_block(s.body)
            elseif t == 'fornum' or t == 'forgen' then
                rw_block(s.body)
            elseif t == 'funcdecl' and s.body and s.body.body then
                rw_block(s.body.body)
            end
        end

        if not is_flattenable(block.stmts) then return end

        local st        = rnd_id()
        local hoist     = collect_local_names(block.stmts)
        local converted = convert_locals(block.stmts)
        local n         = #converted

        if n < 3 then return end

        local conds, blks = {}, {}
        for i = 1, n do
            conds[i] = BINOP('==', ID(st), N(i - 1))
            local body = { converted[i] }
            if converted[i].type ~= 'return' and converted[i].type ~= 'break' then
                body[#body + 1] = ASSIGN({ ID(st) }, { N(i) })
            end
            blks[i] = BLOCK(body)
        end

        local prelude = {}
        if #hoist > 0 then
            prelude[#prelude + 1] = LOCAL(hoist, {})
        end
        prelude[#prelude + 1] = LOCAL({ st }, { N(0) })
        prelude[#prelude + 1] = WHILE(TRU(), BLOCK({
            IF(conds, blks, BLOCK({ BREAK() }))
        }))

        block.stmts = { DO(BLOCK(prelude)) }
    end

    rw_block(ast)
end

function M.apply(ast)
    flatten_blocks(ast)
end

return M
