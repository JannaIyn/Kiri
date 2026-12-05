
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

        -- Allocate collision-free random integer state IDs (n real + exit + 1-2 decoys)
        local used_ids = {}
        local function next_state_id()
            local id
            repeat
                id = math.random(1000, 99999)
            until not used_ids[id]
            used_ids[id] = true
            return id
        end

        local state_ids = {}
        for i = 1, n do state_ids[i] = next_state_id() end
        local exit_id = next_state_id()

        local cases = {}
        for i = 1, n do
            local cur_id  = state_ids[i]
            local next_id = (i < n) and state_ids[i + 1] or exit_id
            local body    = { converted[i] }
            if converted[i].type ~= 'return' and converted[i].type ~= 'break' then
                if math.random(2) == 1 then
                    body[#body + 1] = ASSIGN({ ID(st) }, { N(next_id) })
                else
                    local delta = next_id - cur_id
                    if delta >= 0 then
                        body[#body + 1] = ASSIGN({ ID(st) }, { BINOP('+', ID(st), N(delta)) })
                    else
                        body[#body + 1] = ASSIGN({ ID(st) }, { BINOP('-', ID(st), N(-delta)) })
                    end
                end
            end
            cases[#cases + 1] = {
                cond = BINOP('==', ID(st), N(cur_id)),
                blk  = BLOCK(body),
            }
        end

        -- Inject 1-2 unreachable decoy states to defeat linear CFG recovery
        local n_decoy = math.random(1, 2)
        for _ = 1, n_decoy do
            local decoy_id  = next_state_id()
            local decoy_nxt = state_ids[math.random(1, n)]
            local dv        = rnd_id()
            local decoy_body = {
                LOCAL({ dv }, { N(math.random(10, 999)) }),
                ASSIGN({ ID(dv) }, { BINOP('+', ID(dv), N(math.random(1, 99))) }),
                ASSIGN({ ID(st) }, { N(decoy_nxt) }),
            }
            cases[#cases + 1] = {
                cond = BINOP('==', ID(st), N(decoy_id)),
                blk  = BLOCK(decoy_body),
            }
        end

        -- Shuffle dispatcher branches so state flow is non-sequential in source
        for i = #cases, 2, -1 do
            local j = math.random(1, i)
            cases[i], cases[j] = cases[j], cases[i]
        end

        local conds, blks = {}, {}
        for i = 1, #cases do
            conds[i] = cases[i].cond
            blks[i]  = cases[i].blk
        end

        local prelude = {}
        if #hoist > 0 then
            prelude[#prelude + 1] = LOCAL(hoist, {})
        end
        prelude[#prelude + 1] = LOCAL({ st }, { N(state_ids[1]) })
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
