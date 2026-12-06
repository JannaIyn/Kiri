
local M = {}

function M.build(enc, key1, key2, key3, master_key, level, N, gate_target)
    local mangle  = N.mangle
    local obf_num = N.obf_num

    local N_COMP   = (level >= 3) and 5 or 4
    local _pad_lo  = (level >= 3) and 4 or (level >= 2) and 2 or 1
    local _pad_hi  = (level >= 3) and 16 or (level >= 2) and 8 or 4

    local poly_degree = (level >= 3) and 3 or ({1, 2, 2, 3})[math.random(4)]
    local mask_a  = math.random(1, 255)
    local mask_b  = math.random(0, 255)
    local mask_c  = (poly_degree >= 2) and math.random(1, 255) or 0
    local mask_d  = (poly_degree == 3) and math.random(1, 255) or 0
    local lcg_mul  = math.random(1, 127) * 2 + 1
    local lcg_add  = math.random(1, 65535)
    local lcg_mod  = 1048576
    local lcg_seed = math.random(1, 1048575)

    local pad_lens = {}
    for _pi = 1, N_COMP + 1 do pad_lens[_pi] = math.random(_pad_lo, _pad_hi) end

    local order = {}
    for _oi = 1, N_COMP do order[_oi] = _oi end
    for k = N_COMP, 2, -1 do
        local j = math.random(1, k)
        order[k], order[j] = order[j], order[k]
    end

    local components = {
        [1] = key1,
        [2] = key2,
        [3] = master_key,
        [4] = enc,
        [5] = key3 or "",
    }
    local lens = { #key1, #key2, #master_key, #enc, key3 and #key3 or 0 }

    local positions = {}
    local blob = {}
    for _ = 1, pad_lens[1] do blob[#blob+1] = math.random(0, 255) end
    for slot = 1, N_COMP do
        local ci   = order[slot]
        local data = components[ci]
        positions[ci] = #blob + 1
        for ii = 1, #data do blob[#blob+1] = data:byte(ii) end
        for _  = 1, pad_lens[slot + 1] do blob[#blob+1] = math.random(0, 255) end
    end

    local blob_hash = 0
    for ii = 1, #blob do
        blob_hash = (blob_hash * 3 + blob[ii]) % 256
    end

    for ii = 1, #blob do
        local i256 = ii % 256
        local pm
        if poly_degree == 1 then
            pm = (i256 * mask_a + mask_b) % 256
        elseif poly_degree == 2 then
            pm = (i256 * i256 * mask_c + i256 * mask_a + mask_b) % 256
        else
            pm = (i256 * i256 * i256 * mask_d + i256 * i256 * mask_c + i256 * mask_a + mask_b) % 256
        end
        blob[ii] = (blob[ii] + pm + gate_target) % 256
    end
    do
        local _st = lcg_seed
        for ii = 1, #blob do
            _st = (_st * lcg_mul + lcg_add) % lcg_mod
            blob[ii] = (blob[ii] + _st % 256) % 256
        end
    end

    local nc   = math.random(2, 4)
    local blen = #blob
    local cuts = {}; cuts[0] = 0; cuts[nc] = blen
    for ci = 1, nc - 1 do
        local base = math.floor(blen * ci / nc)
        local lo   = math.max(cuts[ci-1] + 8, base - 16)
        local hi   = math.min(blen - (nc - ci) * 8, base + 16)
        cuts[ci]   = (lo <= hi) and math.random(lo, hi) or base
    end

    local chunks = {}
    for ci = 1, nc do
        local cstart = cuts[ci-1] + 1
        local cstop  = cuts[ci]
        local cb = {}
        for ii = cstart, cstop do cb[#cb+1] = blob[ii] end
        local cblen = #cb
        local rem = cblen % 3
        if rem == 1 then cb[#cb+1]=0; cb[#cb+1]=0
        elseif rem == 2 then cb[#cb+1]=0 end

        local sa = {}
        for c = 33, 126 do
            if c ~= 34 and c ~= 44 and c ~= 59 and c ~= 92 then
                sa[#sa+1] = string.char(c)
            end
        end
        for k = #sa, 2, -1 do
            local j = math.random(1, k); sa[k], sa[j] = sa[j], sa[k]
        end
        local alpha = {}
        for ii = 1, 64 do alpha[ii] = sa[ii] end

        local ep = {}; local gc = 0; local gn = math.random(24, 48)
        for ii = 1, #cb, 3 do
            local b0, b1, b2 = cb[ii], cb[ii+1], cb[ii+2]
            local v0 = math.floor(b0 / 4)
            local v1 = (b0 % 4) * 16 + math.floor(b1 / 16)
            local v2 = (b1 % 16) * 4  + math.floor(b2 / 64)
            local v3 = b2 % 64
            ep[#ep+1] = alpha[v0+1] .. alpha[v1+1] .. alpha[v2+1] .. alpha[v3+1]
            gc = gc + 1
            if gc >= gn then
                ep[#ep+1] = (math.random(2) == 1) and "," or ";"
                gc = 0; gn = math.random(24, 48)
            end
        end

        local alpha_str = table.concat(alpha)
        local ep_n = #ep
        local strliteral
        if ep_n >= 8 then
            local _np = math.random(2, 4)
            local _ps = math.floor(ep_n / _np)
            local _parts = {}
            for _pi = 1, _np do
                local _pst = (_pi - 1) * _ps + 1
                local _pen = (_pi == _np) and ep_n or _pi * _ps
                local _pe  = {}
                for _pj = _pst, _pen do _pe[#_pe+1] = ep[_pj] end
                _parts[#_parts+1] = '"' .. table.concat(_pe) .. '"'
            end
            strliteral = table.concat(_parts, '..')
        else
            strliteral = '"' .. table.concat(ep) .. '"'
        end

        chunks[ci] = {
            name_str   = (ci == 1) and N.NAME_STRBOB or mangle(),
            name_nib   = (ci == 1) and N.NAME_NIB    or mangle(),
            strliteral = strliteral,
            alpha_str  = '"' .. alpha_str .. '"',
            cblen      = cblen,
            reg_slot   = 0,  -- filled in by init.lua
        }
    end
    chunks.n = nc

    return {
        chunks      = chunks,
        poly_degree = poly_degree,
        mask_a      = mask_a,
        mask_b      = mask_b,
        mask_c      = mask_c,
        mask_d      = mask_d,
        lcg_mul     = lcg_mul,
        lcg_add     = lcg_add,
        lcg_mod     = lcg_mod,
        lcg_seed    = lcg_seed,
        positions   = positions,
        lens        = lens,
        N_COMP      = N_COMP,
        obf_num     = obf_num,
        blob_hash   = blob_hash,
    }
end

return M
