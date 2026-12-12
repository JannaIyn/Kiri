
local C      = require('obfuscator.ast.common')
local rnd_id = C.rnd_id
local N, ID, TRU                            = C.N, C.ID, C.TRU
local BINOP, ASSIGN, LOCAL, BLOCK, DO, WHILE, BREAK, IF =
      C.BINOP, C.ASSIGN, C.LOCAL, C.BLOCK, C.DO, C.WHILE, C.BREAK, C.IF

local M = {}

local function is_step_stmt(t)
    return t == 'assign' or t == 'call_stmt' or t == 'local'
end

local function collect_local_names(stmts)
    local names = {}
    local seen  = {}
    for _, s in ipairs(stmts) do
        if s.type == 'local' then
            for _, n in ipairs(s.names) do
                if seen[n] then return nil end
                seen[n] = true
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

local function build_flattened_stmts(slice, hoist_outer)
    local hoist = collect_local_names(slice)
    if not hoist or #hoist > 80 then return nil end
    local converted = convert_locals(slice)
    local n         = #converted
    if n < 3 then return nil end

    local st = rnd_id()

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

    -- Inject 1 unreachable decoy state to defeat linear CFG recovery
    local n_decoy = 1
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

    local do_body = {}
    if not hoist_outer and #hoist > 0 then
        do_body[#do_body + 1] = LOCAL(hoist, {})
    end
    do_body[#do_body + 1] = LOCAL({ st }, { N(state_ids[1]) })
    do_body[#do_body + 1] = WHILE(TRU(), BLOCK({
        IF(conds, blks, BLOCK({ BREAK() }))
    }))

    local out = {}
    if hoist_outer and #hoist > 0 then
        out[#out + 1] = LOCAL(hoist, {})
    end
    out[#out + 1] = DO(BLOCK(do_body))
    return out
end

local function flatten_blocks(ast, only_forced)
    local rw_block, scan_expr
    local flat_budget = 16

    scan_expr = function(e, in_forced)
        if not e then return end
        local t = e.type
        if t == 'func' then
            if e.force_virt and not e.fast then
                rw_block(e.body, false, true)
            elseif in_forced and not e.fast then
                rw_block(e.body, false, true)
            end
        elseif t == 'paren' then
            scan_expr(e.inner, in_forced)
        elseif t == 'binop' then
            scan_expr(e.a, in_forced); scan_expr(e.b, in_forced)
        elseif t == 'unop' then
            scan_expr(e.a, in_forced)
        elseif t == 'index' then
            scan_expr(e.obj, in_forced); scan_expr(e.key, in_forced)
        elseif t == 'call' then
            scan_expr(e.fn, in_forced)
            for _, a in ipairs(e.args) do scan_expr(a, in_forced) end
        elseif t == 'mcall' then
            scan_expr(e.obj, in_forced)
            for _, a in ipairs(e.args) do scan_expr(a, in_forced) end
        elseif t == 'table' then
            for _, f in ipairs(e.fields) do
                if f.kind == 'hash' then scan_expr(f.key, in_forced) end
                scan_expr(f.val, in_forced)
            end
        end
    end

    rw_block = function(block, in_repeat, in_forced)
        for _, s in ipairs(block.stmts) do
            local t = s.type
            if t == 'local' then
                for _, e in ipairs(s.exprs) do scan_expr(e, in_forced) end
            elseif t == 'assign' then
                for _, e in ipairs(s.targets) do scan_expr(e, in_forced) end
                for _, e in ipairs(s.exprs) do scan_expr(e, in_forced) end
            elseif t == 'call_stmt' then
                scan_expr(s.expr, in_forced)
            elseif t == 'return' then
                for _, e in ipairs(s.exprs) do scan_expr(e, in_forced) end
            elseif t == 'if' then
                for i = 1, #s.conds do
                    scan_expr(s.conds[i], in_forced)
                    rw_block(s.blocks[i], false, in_forced)
                end
                if s.else_block then rw_block(s.else_block, false, in_forced) end
            elseif t == 'repeat' then
                rw_block(s.body, true, in_forced)
                scan_expr(s.cond, in_forced)
            elseif t == 'while' then
                scan_expr(s.cond, in_forced)
                rw_block(s.body, false, in_forced)
            elseif t == 'do' then
                rw_block(s.body, false, in_forced)
            elseif t == 'fornum' then
                scan_expr(s.init, in_forced); scan_expr(s.limit, in_forced)
                if s.step then scan_expr(s.step, in_forced) end
                rw_block(s.body, false, in_forced)
            elseif t == 'forgen' then
                for _, e in ipairs(s.exprs) do scan_expr(e, in_forced) end
                rw_block(s.body, false, in_forced)
            elseif t == 'funcdecl' and s.body and s.body.body and not s.body.fast then
                rw_block(s.body.body, false, in_forced or s.body.force_virt)
            end
        end

        if only_forced and not in_forced then return end
        if not in_forced and flat_budget <= 0 then return end
        local stmts = block.stmts
        local total = #stmts
        if total < 4 then return end

        local new_stmts = {}
        local idx = 1
        while idx <= total do
            local t = stmts[idx].type
            if (in_forced or flat_budget > 0) and is_step_stmt(t) then
                local run_end = idx
                while run_end + 1 <= total and is_step_stmt(stmts[run_end + 1].type) do
                    run_end = run_end + 1
                end
                if run_end + 1 == total and stmts[total].type == 'return' then
                    run_end = total
                end
                local run_len = run_end - idx + 1
                if run_len >= 4 then
                    local cur = idx
                    while cur <= run_end do
                        local rem = run_end - cur + 1
                        if (not in_forced and flat_budget <= 0) or rem < 4 then
                            for k = cur, run_end do new_stmts[#new_stmts + 1] = stmts[k] end
                            break
                        end
                        local chunk_end
                        if rem <= 18 then
                            chunk_end = run_end
                        elseif rem <= 22 then
                            chunk_end = cur + 14
                        else
                            chunk_end = cur + 17
                        end
                        local slice = {}
                        for k = cur, chunk_end do slice[#slice + 1] = stmts[k] end
                        local built = build_flattened_stmts(slice, in_repeat or (chunk_end < total))
                        if built then
                            if not in_forced then flat_budget = flat_budget - 1 end
                            for _, bs in ipairs(built) do new_stmts[#new_stmts + 1] = bs end
                        else
                            for k = cur, chunk_end do new_stmts[#new_stmts + 1] = stmts[k] end
                        end
                        cur = chunk_end + 1
                    end
                    idx = run_end + 1
                else
                    for k = idx, run_end do new_stmts[#new_stmts + 1] = stmts[k] end
                    idx = run_end + 1
                end
            else
                new_stmts[#new_stmts + 1] = stmts[idx]
                idx = idx + 1
            end
        end
        block.stmts = new_stmts
    end

    rw_block(ast, false, false)
end

function M.apply(ast, only_forced)
    flatten_blocks(ast, only_forced)
end

return M
