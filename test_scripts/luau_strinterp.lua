-- Luau string interpolation test
local name = "World"
local n = 42
local greeting = `Hello, {name}!`
print(greeting)

local msg = `n = {n}, n*2 = {n * 2}`
print(msg)

-- empty interp
local empty = `just text`
print(empty)

-- nested braces in expression
local t = {x = 10}
local r = `x is {t.x}`
print(r)

-- escapes
local esc = `back\`tick and \{brace\}`
print(esc)
