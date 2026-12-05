
local lex    = require('obfuscator.lexer')
local par    = require('obfuscator.parser')
local com    = require('obfuscator.vm.compiler')
local vm_mod = require('obfuscator.vm.source')
local cg     = require('obfuscator.vm.codegen')
local tr     = require('obfuscator.vm.transforms')
local loader = require('obfuscator.loader')

-- Individual AST sub-modules (for per-layer control)
local ast_rename   = require('obfuscator.ast.rename')
local ast_dead     = require('obfuscator.ast.dead_code')
local ast_flatten  = require('obfuscator.ast.flatten')
local ast_fracture = require('obfuscator.ast.fracture')

local script_path = arg and arg[1]
if not script_path then error("No script path provided") end
local f = io.open(script_path, "r")
if not f then error("Could not open script file") end
local source = f:read("*a")
f:close()
if not source or #source == 0 then error("Empty script") end

local OBF_LEVEL = (arg and arg[2] and tonumber(arg[2])) or 1
if OBF_LEVEL ~= 1 and OBF_LEVEL ~= 2 and OBF_LEVEL ~= 3 then OBF_LEVEL = 1 end

-- Parse disabled layers from arg[3] (comma-separated, e.g. "rename,junk,shuffle")
-- Recognised names: rename | deadcode | flatten | fracture | junk | opaque | shuffle
local DISABLED = {}
if arg and arg[3] and arg[3] ~= "" then
    for layer in (arg[3] .. ","):gmatch("([^,]*),") do
        local name = layer:match("^%s*(.-)%s*$"):lower()
        if name ~= "" then DISABLED[name] = true end
    end
end

local tokens = lex.tokenize(source)
local ast    = par.parse(tokens)

-- ── AST-level passes (source transforms) ──────────────────────────────────────
if not DISABLED["rename"]   then ast_rename.apply(ast)   end
if not DISABLED["flatten"]  then ast_flatten.apply(ast)  end
if not DISABLED["deadcode"] then ast_dead.apply(ast)     end
if not DISABLED["fracture"] then ast_fracture.apply(ast) end

local proto = com.compile(ast)

math.randomseed(os.time() * 1000 + math.floor((os.clock() or 0) * 1e6) % 1000000)
for _ = 1, 64 do math.random() end

-- Opcode remapping (always on — fundamental to VM security)
local N_OPS       = #vm_mod.OP_NAMES
local N_DECOYS    = 14
local opc_pool    = {}
local decoy_opcs  = {}
do
    local lo, hi = 1, 254
    local arr = {}
    for v = lo, hi do arr[#arr+1] = v end
    for k = #arr, 2, -1 do
        local j = math.random(1, k)
        arr[k], arr[j] = arr[j], arr[k]
    end
    for i = 1, N_OPS do opc_pool[i] = arr[i] end
    for i = 1, N_DECOYS do decoy_opcs[i] = arr[N_OPS + i] end
end

-- ── VM-level passes (bytecode transforms) ─────────────────────────────────────
if not DISABLED["junk"]    then tr.inject_junk(proto, OBF_LEVEL)              end
if not DISABLED["opaque"]  then tr.inject_opaque_predicates(proto, OBF_LEVEL) end
if not DISABLED["shuffle"] then tr.shuffle_blocks(proto)                       end

local function remap_proto_opcodes(p)
    for i = 1, #p.c do p.c[i][1] = opc_pool[p.c[i][1]] end
    for i = 1, #p.p do remap_proto_opcodes(p.p[i]) end
end
remap_proto_opcodes(proto)

local dec_cfg = {
    bias = math.random(7500000, 8388608),
    ma1 = math.random(17, 251), ma2 = math.random(3, 97), ma3 = math.random(1, 251),
    mb1 = math.random(17, 251), mb2 = math.random(3, 97), mb3 = math.random(1, 251),
    mc1 = math.random(17, 251), mc2 = math.random(3, 97), mc3 = math.random(1, 251),
}

local bin, tags, master_key, opx_seed = cg.serialize(proto, OBF_LEVEL, dec_cfg)
local enc, key1, key2 = cg.encrypt_bytecode(bin)

-- Level-3 rolling XOR key (always on at level 3 — core encryption layer)
local key3
if OBF_LEVEL >= 3 then
    local function _bxor(a, b)
        local r, p = 0, 1
        for _ = 1, 8 do
            local ab, bb = a % 2, b % 2
            if ab ~= bb then r = r + p end
            a = (a - ab) / 2; b = (b - bb) / 2; p = p * 2
        end
        return r
    end
    local k3t = {}
    for i = 1, 32 do k3t[i] = string.char(math.random(0, 255)) end
    key3 = table.concat(k3t)
    local k3l    = #key3
    local enc_out = {}
    for i = 1, #enc do
        enc_out[i] = string.char(_bxor(enc:byte(i), key3:byte(((i-1)%k3l)+1)))
    end
    enc = table.concat(enc_out)
end

math.randomseed(os.time() * 1000 + math.floor((os.clock() or 0) * 1e6) % 1000000)
for _ = 1, 64 do math.random() end

local output = loader.build({
    enc        = enc,
    key1       = key1,
    key2       = key2,
    key3       = key3,
    master_key = master_key,
    tags       = tags,
    opx_seed   = opx_seed,
    opc_pool   = opc_pool,
    decoy_opcs = decoy_opcs,
    dec_cfg    = dec_cfg,
    level      = OBF_LEVEL,
})

io.write(output)
io.stdout:flush()
