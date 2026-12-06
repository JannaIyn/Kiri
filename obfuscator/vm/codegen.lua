
local M = {}

local function bxor(a, b)
    local r, p = 0, 1
    for _ = 1, 8 do
        local ab, bb = a % 2, b % 2
        if ab ~= bb then r = r + p end
        a = (a - ab) / 2; b = (b - bb) / 2; p = p * 2
    end
    return r
end

local function xor_bytes(s, key)
    local out = {}
    local kl = #key
    for i = 1, #s do
        out[i] = string.char(bxor(s:byte(i), key:byte(((i - 1) % kl) + 1)))
    end
    return table.concat(out)
end

local function rand_bytes(n)
    local t = {}
    for i = 1, n do t[i] = string.char(math.random(0, 255)) end
    return table.concat(t)
end

local function pick_distinct_bytes(n)
    local pool = {}
    for b = 0, 255 do pool[#pool+1] = b end
    for i = #pool, 2, -1 do
        local j = math.random(1, i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    local out = {}
    for i = 1, n do out[i] = pool[i] end
    return out
end

local function put_uv(n)
    local t = {}
    while n >= 128 do
        t[#t + 1] = string.char((n % 128) + 128)
        n = math.floor(n / 128)
    end
    t[#t + 1] = string.char(n)
    return table.concat(t)
end

local function put_sv(x, mask)
    local u = (x >= 0) and (x * 2) or (-x * 2 - 1)
    local b0 = u % 128
    if u >= 128 then b0 = b0 + 128 end
    local first = string.char(bxor(b0, mask))
    if u < 128 then return first end
    return first .. put_uv(math.floor(u / 128))
end

function M.serialize(proto, level, dec_cfg)
    math.randomseed(os.time() * 1000 + math.floor((os.clock() or 0) * 1e6) % 1000000)
    for _ = 1, 64 do math.random() end

    dec_cfg = dec_cfg or {}
    local ma1, ma2, ma3 = dec_cfg.ma1 or 131, dec_cfg.ma2 or 17, dec_cfg.ma3 or 5
    local mb1, mb2, mb3 = dec_cfg.mb1 or 73,  dec_cfg.mb2 or 29, dec_cfg.mb3 or 11
    local mc1, mc2, mc3 = dec_cfg.mc1 or 37,  dec_cfg.mc2 or 43, dec_cfg.mc3 or 7

    local tags = pick_distinct_bytes(10)
    local TAG_NIL, TAG_TRUE, TAG_FALSE, TAG_NUM, TAG_STR, TAG_LIST, TAG_PROTO, TAG_CODE, TAG_STRX, TAG_NUMX =
        tags[1], tags[2], tags[3], tags[4], tags[5], tags[6], tags[7], tags[8], tags[9], tags[10]
    level = level or 1

    local master_key = rand_bytes(16)
    local opx_seed   = math.random(1, 255)   -- per-build opcode mask seed
    local function tag(b) return string.char(b) end

    local function cbc_encrypt(plain)
        local salt = rand_bytes(2)
        local r1 = math.random(1, 255)
        local r2 = math.random(0, 127) * 2 + 1
        local r3 = math.random(0, 255)
        local mkl = #master_key
        local sl  = #salt
        local prev = (r1 + r2 + r3) % 256
        local out = {}
        for i = 1, #plain do
            local mkb = master_key:byte(((i - 1) % mkl) + 1)
            local sb  = salt:byte(((i - 1) % sl) + 1)
            local derv = (mkb * r2 + r3 + sb * r1 + prev) % 256
            local eb = bxor(plain:byte(i), derv)
            out[i] = string.char(eb)
            prev = (prev + eb * r1 + i) % 256
        end
        return salt, r1, r2, r3, table.concat(out)
    end

    local encode_value
    local function encode_proto(p, buf)
        buf[#buf+1] = tag(TAG_PROTO)
        buf[#buf+1] = string.char(p.np)
        buf[#buf+1] = p.va and '\1' or '\0'
        encode_value(p.k,  buf)
        buf[#buf+1] = tag(TAG_LIST) .. put_uv(#p.p)
        for i = 1, #p.p do encode_proto(p.p[i], buf) end
        buf[#buf+1] = tag(TAG_CODE) .. put_uv(#p.c)
        for i, ins in ipairs(p.c) do
            local op = ins[1] or 0
            local a  = ins[2] or 0
            local bv = ins[3]
            local c  = ins[4] or 0
            local b  = bv or 0
            local wide = type(bv) == 'table'
            local opx  = (opx_seed * i) % 254
            local cm_a = (opx_seed * ma1 + i * ma2 + ma3) % 256
            local cm_b = (opx_seed * mb1 + i * mb2 + mb3) % 256
            local cm_c = (opx_seed * mc1 + i * mc2 + mc3) % 256
            local hdr_op = ((op + opx - 1) % 254) + 1
            if wide then
                buf[#buf+1] = string.char(0, hdr_op) .. put_sv(a, cm_a)
                encode_value(bv, buf)
                buf[#buf+1] = put_sv(c, cm_c)
            else
                local raw_f = (a ~= 0 and 1 or 0) + (b ~= 0 and 2 or 0) + (c ~= 0 and 4 or 0) + math.random(0, 31) * 8
                local cm_f = (cm_a + cm_b + cm_c) % 256
                local parts = { string.char(hdr_op, bxor(raw_f, cm_f)) }
                if a ~= 0 then parts[#parts+1] = put_sv(a, cm_a) end
                if b ~= 0 then parts[#parts+1] = put_sv(b, cm_b) end
                if c ~= 0 then parts[#parts+1] = put_sv(c, cm_c) end
                buf[#buf+1] = table.concat(parts)
            end
        end
    end

    function encode_value(v, buf)
        local tp = type(v)
        if v == nil then
            buf[#buf+1] = tag(TAG_NIL)
        elseif tp == 'boolean' then
            buf[#buf+1] = v and tag(TAG_TRUE) or tag(TAG_FALSE)
        elseif tp == 'number' then
            local s = tostring(v)
            if level >= 2 then
                local salt, r1, r2, r3, enc = cbc_encrypt(s)
                buf[#buf+1] = tag(TAG_NUMX) .. put_uv(#enc) .. salt .. string.char(r1, r2, r3) .. enc
            else
                local salt = rand_bytes(2)
                local enc  = xor_bytes(s, salt .. master_key)
                buf[#buf+1] = tag(TAG_NUM) .. put_uv(#enc) .. salt .. enc
            end
        elseif tp == 'string' then
            if level >= 2 then
                local salt, r1, r2, r3, enc = cbc_encrypt(v)
                buf[#buf+1] = tag(TAG_STRX) .. put_uv(#enc) .. salt .. string.char(r1, r2, r3) .. enc
            else
                local salt = rand_bytes(2)
                local enc  = xor_bytes(v, salt .. master_key)
                buf[#buf+1] = tag(TAG_STR) .. put_uv(#enc) .. salt .. enc
            end
        elseif tp == 'table' then
            local n = #v
            buf[#buf+1] = tag(TAG_LIST) .. put_uv(n)
            for i = 1, n do encode_value(v[i], buf) end
        else
            error("cannot encode value of type " .. tp)
        end
    end

    local buf = {}
    encode_proto(proto, buf)
    return table.concat(buf), tags, master_key, opx_seed
end

M.DECODER_SOURCE = [==[
local function __decode__(__b__, __tags__, __mk__, __opx__)
    local function __bx8__(a, b)
        if __bxor__ then return __bxor__(a, b) end
        return __xtab__[(a - a % 16) + (b - b % 16) / 16] * 16 + __xtab__[(a % 16) * 16 + (b % 16)]
    end
    local __pos__ = 1
    local __tn__     = __tags__[1]
    local __tt__     = __tags__[2]
    local __tf__     = __tags__[3]
    local __tnum__   = __tags__[4]
    local __tstr__   = __tags__[5]
    local __tlist__  = __tags__[6]
    local __tproto__ = __tags__[7]
    local __tcode__  = __tags__[8]
    local __tstrx__  = __tags__[9]
    local __tnumx__  = __tags__[10]
    local function uv()
        local r, sh = 0, 1
        while true do
            local d = __b__[__pos__]; __pos__ = __pos__ + 1
            if d < 128 then return r + d * sh end
            r = r + (d - 128) * sh
            sh = sh * 128
        end
    end
    local function sv(mask)
        local b0 = __bx8__(__b__[__pos__], mask); __pos__ = __pos__ + 1
        local u
        if b0 < 128 then
            u = b0
        else
            local r, sh = b0 - 128, 128
            while true do
                local d = __b__[__pos__]; __pos__ = __pos__ + 1
                if d < 128 then u = r + d * sh; break end
                r = r + (d - 128) * sh
                sh = sh * 128
            end
        end
        if u % 2 == 0 then return u / 2 end
        return -((u + 1) / 2)
    end
    local __dec_val__, __dec_proto__
    function __dec_val__()
        local t = __b__[__pos__]
        __pos__ = __pos__ + 1
        if t == __tn__ then return nil end
        if t == __tt__ then return true end
        if t == __tf__ then return false end
        if t == __tnum__ then
            local n = uv()
            local salt = {__b__[__pos__], __b__[__pos__+1]}
            __pos__ = __pos__ + 2
            local enc = {}
            for i = 1, n do enc[i] = __b__[__pos__]; __pos__ = __pos__ + 1 end
            return {__fld_e__ = enc, __fld_s__ = salt, __fld_n__ = true}
        end
        if t == __tstr__ then
            local n = uv()
            local salt = {__b__[__pos__], __b__[__pos__+1]}
            __pos__ = __pos__ + 2
            local enc = {}
            for i = 1, n do enc[i] = __b__[__pos__]; __pos__ = __pos__ + 1 end
            return {__fld_e__ = enc, __fld_s__ = salt}
        end
        if t == __tstrx__ then
            local n = uv()
            local salt = {__b__[__pos__], __b__[__pos__+1]}
            __pos__ = __pos__ + 2
            local r1 = __b__[__pos__]; local r2 = __b__[__pos__+1]; local r3 = __b__[__pos__+2]
            __pos__ = __pos__ + 3
            local enc = {}
            for i = 1, n do enc[i] = __b__[__pos__]; __pos__ = __pos__ + 1 end
            return {__fld_e__ = enc, __fld_s__ = salt, __fld_r__ = {r1, r2, r3}}
        end
        if t == __tnumx__ then
            local n = uv()
            local salt = {__b__[__pos__], __b__[__pos__+1]}
            __pos__ = __pos__ + 2
            local r1 = __b__[__pos__]; local r2 = __b__[__pos__+1]; local r3 = __b__[__pos__+2]
            __pos__ = __pos__ + 3
            local enc = {}
            for i = 1, n do enc[i] = __b__[__pos__]; __pos__ = __pos__ + 1 end
            return {__fld_e__ = enc, __fld_s__ = salt, __fld_r__ = {r1, r2, r3}, __fld_n__ = true}
        end
        if t == __tlist__ then
            local n = uv()
            local tt = {}
            for i = 1, n do tt[i] = __dec_val__() end
            return tt
        end
        if t == __tcode__ then
            local n = uv()
            local code = {}
            for i = 1, n do
                local hdr = __b__[__pos__]
                __pos__ = __pos__ + 1
                local __ins__ = {}
                local __rop__
                local opx = (__opx__ * i) % 254
                local a0 = (__opx__*__DEC_MA1__+i*__DEC_MA2__+__DEC_MA3__)%256
                local c0 = (__opx__*__DEC_MC1__+i*__DEC_MC2__+__DEC_MC3__)%256
                if hdr == 0 then
                    local __wh__ = __b__[__pos__]; __pos__ = __pos__ + 1
                    __rop__ = ((__wh__ - 1 - opx) % 254) + 1
                    __ins__[__slot_a__] = sv(a0)
                    __ins__[__slot_b__] = __dec_val__()
                    __ins__[__slot_c__] = sv(c0)
                else
                    local b0 = (__opx__*__DEC_MB1__+i*__DEC_MB2__+__DEC_MB3__)%256
                    local flags = __bx8__(__b__[__pos__], (a0 + b0 + c0) % 256); __pos__ = __pos__ + 1
                    local c1 = flags % 8
                    __rop__ = ((hdr - 1 - opx) % 254) + 1
                    __ins__[__slot_a__] = (c1 % 2 == 1) and sv(a0) or 0
                    __ins__[__slot_b__] = ((c1 - c1 % 2) % 4 ~= 0) and sv(b0) or 0
                    __ins__[__slot_c__] = (c1 >= 4) and sv(c0) or 0
                end
                __ins__[__slot_op__] = __SCRAMBLE_OP__
                code[i] = __ins__
            end
            return code
        end
        error()
    end
    function __dec_proto__()
        __pos__ = __pos__ + 1
        local np = __b__[__pos__]; __pos__ = __pos__ + 1
        local va = __b__[__pos__] ~= 0; __pos__ = __pos__ + 1
        local k  = __dec_val__()
        __pos__ = __pos__ + 1
        local nP = uv()
        local protos = {}
        for i = 1, nP do protos[i] = __dec_proto__() end
        local code = __dec_val__()
        return {__fld_np__=np, __fld_va__=va, __fld_k__=k, __fld_p__=protos, __fld_c__=code}
    end
    return __dec_proto__()
end
]==]

local function rc4(s, key)
    local S = {}
    for i = 0, 255 do S[i] = i end
    local j = 0
    for i = 0, 255 do
        j = (j + S[i] + key:byte((i % #key) + 1)) % 256
        S[i], S[j] = S[j], S[i]
    end
    local out = {}
    local i, jj = 0, 0
    for k = 1, #s do
        i = (i + 1) % 256
        jj = (jj + S[i]) % 256
        S[i], S[jj] = S[jj], S[i]
        local kbyte = S[(S[i] + S[jj]) % 256]
        out[k] = string.char(bxor(s:byte(k), kbyte))
    end
    return table.concat(out)
end

function M.encrypt_bytecode(bin)
    local key1 = rand_bytes(32)
    local key2 = rand_bytes(32)
    local enc = xor_bytes(bin, key1)
    enc = rc4(enc, key2)
    return enc, key1, key2
end

function M.bytes_table_literal(s)
    local parts = {}
    if type(s) == 'string' then
        for i = 1, #s do parts[i] = tostring(s:byte(i)) end
    else
        for i = 1, #s do parts[i] = tostring(s[i]) end
    end
    local lines = {}
    local PER_LINE = 16
    for i = 1, #parts, PER_LINE do
        local hi = math.min(i + PER_LINE - 1, #parts)
        local row = {}
        for j = i, hi do row[#row + 1] = parts[j] end
        lines[#lines + 1] = table.concat(row, ',')
    end
    return '{\n' .. table.concat(lines, ',\n') .. '\n}'
end

function M.char_table_literal()
    local parts = {}
    for i = 0, 255 do parts[i + 1] = '"\\' .. tostring(i) .. '"' end
    local lines = {}
    local PER_LINE = 16
    for i = 1, #parts, PER_LINE do
        local hi = math.min(i + PER_LINE - 1, #parts)
        local row = {}
        for j = i, hi do row[#row + 1] = parts[j] end
        lines[#lines + 1] = table.concat(row, ',')
    end
    return '{[0]=\n' .. table.concat(lines, ',\n') .. '\n}'
end

return M
