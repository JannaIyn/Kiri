
local macros    = require('obfuscator.ast.macros')
local dead_code = require('obfuscator.ast.dead_code')
local fracture  = require('obfuscator.ast.fracture')
local rename    = require('obfuscator.ast.rename')
local flatten   = require('obfuscator.ast.flatten')

local M = {}

function M.apply(ast, level)
    level = level or 1
    macros.apply(ast)
    rename.apply(ast)
    flatten.apply(ast)
    dead_code.apply(ast)
    fracture.apply(ast)
end

return M
