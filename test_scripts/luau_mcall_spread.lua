local obj = {
    name = "obj",
}
function obj:greet(prefix, msg, flag)
    print(self.name, prefix, msg, tostring(flag))
end

local function getTriple()
    return "hi", "there", true
end

-- This is the failing pattern: method call where last arg is a multi-return.
obj:greet(getTriple())

-- Also test vararg spread into method call.
local function viaVararg(...)
    obj:greet(...)
end
viaVararg("re", "hello", false)

-- And table.unpack spread.
local args = {"un", "pack", true}
obj:greet(table.unpack and table.unpack(args) or unpack(args))

print("MCALL DONE")
