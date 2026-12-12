
local VM = require('obfuscator.vm.source')
local OP = VM.OP

local M = {}

local JUMP_FIELD = {
    [OP.JMP]        = 2,
    [OP.JMPF]       = 2,
    [OP.JMPT]       = 2,
    [OP.JMPF_NP]    = 2,
    [OP.JMPT_NP]    = 2,
    [OP.FORNUM_PREP]= 3,
    [OP.FORNUM_LOOP]= 3,
    [OP.FORGEN_LOOP]= 4,
}

local TERMINAL = {
    [OP.JMP]         = true,
    [OP.RETURN]      = true,
    [OP.FORNUM_PREP] = true,
    [OP.CRASH]       = true,
}

local JUNK_VARIANTS = {
    function() return {{OP.LOADNIL}, {OP.POP, 1}} end,
    function() return {{OP.LOADBOOL, 0}, {OP.POP, 1}} end,
    function() return {{OP.LOADBOOL, 1}, {OP.POP, 1}} end,
    function() return {{OP.LOADNIL}, {OP.LOADNIL}, {OP.POP, 2}} end,
}

local function inject_junk_proto(p, density, only_forced)
    if p.fast then
        for _, child in ipairs(p.p) do inject_junk_proto(child, density, only_forced) end
        return
    end
    if only_forced and not p.force_virt then
        for _, child in ipairs(p.p) do inject_junk_proto(child, density, only_forced) end
        return
    end
    local orig = p.c
    local n = #orig

    local junk_before = {}   -- junk_before[i] = list of instr-tables (or nil)
    local new_abs    = {}    -- new_abs[i]     = position of orig[i] in new code

    local base_density = p.force_virt and 4 or density
    local eff_density = (not p.force_virt and #orig > 300) and math.max(base_density, math.floor(#orig / 28)) or base_density
    local cur = 0
    for i = 1, n do
        local junk = nil
        if i > 1 and math.random(eff_density) == 1 then
            local variant = JUNK_VARIANTS[math.random(#JUNK_VARIANTS)]
            junk = variant()
        end
        junk_before[i] = junk
        if junk then cur = cur + #junk end
        cur = cur + 1
        new_abs[i] = cur    -- instruction i lands HERE (after its junk)
    end
    local new_total = cur

    local function new_pc(orig_i)
        if orig_i <= n then return new_abs[orig_i]
        else return new_total + 1 end
    end

    local new_code = {}
    for i = 1, n do
        local junk = junk_before[i]
        if junk then
            for _, ji in ipairs(junk) do
                new_code[#new_code + 1] = ji
            end
        end
        local ins = orig[i]
        local jf  = JUMP_FIELD[ins[1]]
        if jf then
            local copy = {}
            for k = 1, #ins do copy[k] = ins[k] end
            local orig_target = (i + 1) + ins[jf]
            local my_new_pc   = new_abs[i]
            local tgt_new_pc  = new_pc(orig_target)
            copy[jf] = tgt_new_pc - (my_new_pc + 1)
            new_code[#new_code + 1] = copy
        else
            new_code[#new_code + 1] = ins
        end
    end
    p.c = new_code

    for _, child in ipairs(p.p) do inject_junk_proto(child, density, only_forced) end
end

function M.inject_junk(proto, level, only_forced)
    local density = (level >= 3) and 7 or (level >= 2) and 9 or 12
    inject_junk_proto(proto, density, only_forced)
end

local function find_leaders(code)
    local n = #code
    local leader = {}
    leader[1] = true
    for i = 1, n do
        local ins = code[i]
        local jf  = JUMP_FIELD[ins[1]]
        if jf then
            if i + 1 <= n then leader[i + 1] = true end
            local target = (i + 1) + ins[jf]
            if target >= 1 and target <= n then leader[target] = true end
        end
    end
    local out = {}
    for i = 1, n do if leader[i] then out[#out + 1] = i end end
    return out
end

local function shuffle_blocks_proto(p, only_forced)
    if p.fast then
        for _, child in ipairs(p.p) do shuffle_blocks_proto(child, only_forced) end
        return
    end
    if only_forced and not p.force_virt then
        for _, child in ipairs(p.p) do shuffle_blocks_proto(child, only_forced) end
        return
    end
    local code = p.c
    local n = #code
    if n <= 2 then
        for _, child in ipairs(p.p) do shuffle_blocks_proto(child, only_forced) end
        return
    end

    local starts = find_leaders(code)
    if #starts <= 1 then
        for _, child in ipairs(p.p) do shuffle_blocks_proto(child, only_forced) end
        return
    end

    local raw_blocks = {}
    for bi = 1, #starts do
        local s = starts[bi]
        local e = (starts[bi + 1] or (n + 1)) - 1
        local last_op = code[e][1]
        raw_blocks[bi] = {
            orig_start    = s,
            orig_end      = e,
            orig_len      = e - s + 1,
            falls_through = not TERMINAL[last_op],
        }
    end

    local blocks
    if #raw_blocks > 24 then
        blocks = {}
        blocks[1] = {
            orig_start    = raw_blocks[1].orig_start,
            orig_end      = raw_blocks[1].orig_end,
            orig_len      = raw_blocks[1].orig_len,
            falls_through = raw_blocks[1].falls_through,
            next_block    = 2,
        }
        local target_groups = 24
        local stride = math.max(2, math.ceil((#raw_blocks - 1) / target_groups))
        local idx = 2
        while idx <= #raw_blocks do
            local g_end = math.min(#raw_blocks, idx + math.random(math.max(1, stride - 1), stride + 1) - 1)
            local first_b = raw_blocks[idx]
            local last_b  = raw_blocks[g_end]
            local bi = #blocks + 1
            blocks[bi] = {
                orig_start    = first_b.orig_start,
                orig_end      = last_b.orig_end,
                orig_len      = last_b.orig_end - first_b.orig_start + 1,
                falls_through = last_b.falls_through,
                next_block    = bi + 1,
            }
            idx = g_end + 1
        end
    else
        blocks = raw_blocks
        for bi = 1, #blocks do blocks[bi].next_block = bi + 1 end
    end

    local order = {1}
    local rest  = {}
    for bi = 2, #blocks do rest[#rest + 1] = bi end
    for k = #rest, 2, -1 do
        local j = math.random(1, k)
        rest[k], rest[j] = rest[j], rest[k]
    end
    for _, v in ipairs(rest) do order[#order + 1] = v end

    local new_start = {}   -- new_start[orig_bi] = new PC
    local cur = 1
    for _, orig_bi in ipairs(order) do
        new_start[orig_bi] = cur
        local b = blocks[orig_bi]
        cur = cur + b.orig_len + (b.falls_through and 1 or 0)
    end
    local new_total_plus1 = cur   -- one past the last new instruction

    local pc_to_block = {}
    for bi, b in ipairs(blocks) do
        for pc = b.orig_start, b.orig_end do
            pc_to_block[pc] = bi
        end
    end

    local function orig_to_new(orig_pc)
        if orig_pc > n then return new_total_plus1 end
        local bi = pc_to_block[orig_pc]
        if not bi then
            return orig_pc
        end
        return new_start[bi] + (orig_pc - blocks[bi].orig_start)
    end

    local new_code = {}
    for _, orig_bi in ipairs(order) do
        local b = blocks[orig_bi]
        for j = 0, b.orig_len - 1 do
            local orig_pc = b.orig_start + j
            local ins = code[orig_pc]
            local jf  = JUMP_FIELD[ins[1]]
            if jf then
                local copy = {}
                for k = 1, #ins do copy[k] = ins[k] end
                local orig_target  = (orig_pc + 1) + ins[jf]
                local new_jump_pc  = new_start[orig_bi] + j
                local new_tgt_pc   = orig_to_new(orig_target)
                copy[jf] = new_tgt_pc - (new_jump_pc + 1)
                new_code[#new_code + 1] = copy
            else
                new_code[#new_code + 1] = ins
            end
        end
        if b.falls_through then
            local jmp_new_pc = new_start[orig_bi] + b.orig_len
            local next_bi    = b.next_block
            local tgt_new_pc = (next_bi <= #blocks) and new_start[next_bi]
                                                      or new_total_plus1
            new_code[#new_code + 1] = {OP.JMP, tgt_new_pc - (jmp_new_pc + 1)}
        end
    end

    p.c = new_code

    for _, child in ipairs(p.p) do shuffle_blocks_proto(child, only_forced) end
end

function M.shuffle_blocks(proto, only_forced)
    shuffle_blocks_proto(proto, only_forced)
end

local DEAD_INSTR_VARIANTS = {
    function() return {{OP.LOADNIL},                              {OP.POP, 1}} end,
    function() return {{OP.LOADBOOL, 0},                          {OP.POP, 1}} end,
    function() return {{OP.LOADBOOL, 1},                          {OP.POP, 1}} end,
    function() return {{OP.NEWTABLE},   {OP.LEN},                 {OP.POP, 1}} end,
    function() return {{OP.LOADNIL},    {OP.LOADNIL},   {OP.EQ},  {OP.POP, 1}} end,
    function() return {{OP.LOADBOOL,0}, {OP.LOADBOOL,1},{OP.NEQ}, {OP.POP, 1}} end,
    function() return {{OP.LOADBOOL,0}, {OP.LOADBOOL,1},{OP.EQ},  {OP.POP, 1}} end,
    function() return {{OP.LOADBOOL, 1},{OP.NOT},                 {OP.POP, 1}} end,
    function() return {{OP.LOADNIL},    {OP.LOADNIL},   {OP.NEQ}, {OP.POP, 1}} end,
    function()
        local b1 = math.random(0, 1); local b2 = math.random(0, 1)
        return {{OP.LOADBOOL, b1}, {OP.LOADBOOL, b2}, {OP.EQ}, {OP.NOT}, {OP.POP, 1}}
    end,
    function() return {{OP.LOADBOOL,1},{OP.LOADBOOL,1},{OP.EQ},{OP.NOT},{OP.POP,1}} end,
}

local function make_dead_instrs()
    local dead = {}
    for _, ins in ipairs(DEAD_INSTR_VARIANTS[math.random(#DEAD_INSTR_VARIANTS)]()) do
        dead[#dead + 1] = ins
    end
    return dead
end

local function find_or_add_const(k, v)
    for i, cv in ipairs(k) do
        if cv == v then return i end
    end
    k[#k + 1] = v
    return #k
end

local function rand_tag_str(len)
    local chars = "abcdefghijklmnopqrstuvwxyz0123456789"
    local t = {}
    for i = 1, len do
        local idx = math.random(1, #chars)
        t[i] = chars:sub(idx, idx)
    end
    return table.concat(t)
end

local function make_opaque_pred(k)
    local pos_idx, zero_idx
    for i, v in ipairs(k) do
        if type(v) == 'number' then
            if not pos_idx and v >= 1 and v <= 9999 and math.floor(v) == v then
                pos_idx = i
            end
            if not zero_idx and v == 0 then
                zero_idx = i
            end
        end
        if pos_idx and zero_idx then break end
    end
    if not pos_idx then
        pos_idx = find_or_add_const(k, math.random(1, 9999))
    end
    if not zero_idx then
        zero_idx = find_or_add_const(k, 0)
    end

    -- All predicates are 100% pure-VM (zero _ENV/global access -> immune to custom setfenv)
    local form = math.random(6)
    if form == 1 then
        -- #{} == 0 (table allocation + length check)
        return {{OP.NEWTABLE}, {OP.LEN}, {OP.LOADK, zero_idx}, {OP.EQ}}
    elseif form == 2 then
        -- #(s1 .. s2) == (#s1 + #s2)
        local s1 = rand_tag_str(math.random(2, 4))
        local s2 = rand_tag_str(math.random(2, 4))
        local s1_i = find_or_add_const(k, s1)
        local s2_i = find_or_add_const(k, s2)
        local ln_i = find_or_add_const(k, #s1 + #s2)
        return {{OP.LOADK, s1_i}, {OP.LOADK, s2_i}, {OP.CONCAT, 2}, {OP.LEN}, {OP.LOADK, ln_i}, {OP.EQ}}
    elseif form == 3 then
        -- (x % x) == 0 for integer x >= 1
        return {{OP.LOADK, pos_idx}, {OP.DUP}, {OP.MOD}, {OP.LOADK, zero_idx}, {OP.EQ}}
    elseif form == 4 then
        return {{OP.LOADK, pos_idx}, {OP.DUP}, {OP.EQ}}
    elseif form == 5 then
        return {{OP.LOADK, pos_idx}, {OP.LOADK, zero_idx}, {OP.GT}}
    else
        return {{OP.LOADK, pos_idx}, {OP.DUP}, {OP.MUL}, {OP.LOADK, zero_idx}, {OP.GE}}
    end
end

local function inject_opaque_proto(p, density, only_forced)
    if p.fast then
        for _, child in ipairs(p.p) do inject_opaque_proto(child, density, only_forced) end
        return
    end
    if only_forced and not p.force_virt then
        for _, child in ipairs(p.p) do inject_opaque_proto(child, density, only_forced) end
        return
    end
    local orig = p.c
    local n    = #orig

    local insertions = {}
    local base_density = p.force_virt and 5 or density
    local eff_density = (not p.force_virt and #orig > 250) and math.max(base_density, math.floor(#orig / 24)) or base_density
    for i = 2, n do
        if math.random(eff_density) == 1 then
            local pred  = make_opaque_pred(p.k)
            local dead  = make_dead_instrs()
            local block = {}
            for _, ins in ipairs(pred) do block[#block + 1] = ins end
            block[#block + 1] = {OP.JMPT, #dead}
            for _, ins in ipairs(dead) do block[#block + 1] = ins end
            insertions[i] = block
        end
    end

    local new_abs = {}
    local cur = 0
    for i = 1, n do
        if insertions[i] then cur = cur + #insertions[i] end
        cur = cur + 1
        new_abs[i] = cur
    end
    local new_total = cur
    local function new_pc(orig_i)
        if orig_i <= n then return new_abs[orig_i] else return new_total + 1 end
    end

    local new_code = {}
    for i = 1, n do
        if insertions[i] then
            for _, ins in ipairs(insertions[i]) do
                new_code[#new_code + 1] = ins
            end
        end
        local ins = orig[i]
        local jf  = JUMP_FIELD[ins[1]]
        if jf then
            local copy = {}
            for k = 1, #ins do copy[k] = ins[k] end
            local orig_target = (i + 1) + ins[jf]
            local my_new_pc   = new_abs[i]
            local tgt_new_pc  = new_pc(orig_target)
            copy[jf] = tgt_new_pc - (my_new_pc + 1)
            new_code[#new_code + 1] = copy
        else
            new_code[#new_code + 1] = ins
        end
    end
    p.c = new_code

    for _, child in ipairs(p.p) do inject_opaque_proto(child, density, only_forced) end
end

function M.inject_opaque_predicates(proto, level, only_forced)
    local density = (level >= 3) and 10 or (level >= 2) and 14 or 20
    inject_opaque_proto(proto, density, only_forced)
end

return M
