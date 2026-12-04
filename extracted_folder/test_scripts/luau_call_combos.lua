-- Stress combinations of call/mcall/spread/multi-return that could
-- produce stale-mark / wrong-fn-slot bugs.

local function many() return 1, 2, 3 end
local function take(...) local t = {...} return #t, t[1], t[#t] end
local obj = {}
function obj:double(a, b, c) return (a or 0) * 2, (b or 0) * 2, (c or 0) * 2 end
function obj:sum(...) local s = 0 for _, v in ipairs({...}) do s = s + v end return s end
function obj:identity(...) return ... end

-- 1. mcall in `local x =` with no spread
local a = obj:double(10)
print("c1:", a)

-- 2. mcall in `local x, y, z =` with multi-return mcall (UNPACK_TO 3)
local p, q, r = obj:double(1, 2, 3)
print("c2:", p, q, r)

-- 3. mcall with spread arg via call: obj:Method(many())
local s1 = obj:sum(many())
print("c3:", s1)

-- 4. mcall with spread arg via vararg
local function wrap(...) return obj:sum(...) end
print("c4:", wrap(10, 20, 30))

-- 5. mcall as last arg of a call with spread to outer
print("c5:", take(obj:identity(many())))

-- 6. mcall in table literal as last (no inner spread)
local t1 = { 100, 200, obj:identity("x", "y") }
print("c6:", t1[1], t1[2], t1[3], t1[4])

-- 7. mcall in table literal as last (with inner spread)
local t2 = { 100, obj:identity(many()) }
print("c7:", t2[1], t2[2], t2[3], t2[4])

-- 8. mcall in return with spread
local function r1() return obj:identity(many()) end
print("c8:", r1())

-- 9. nested mcall: a():b():c()
local function makeA()
    local A = {}
    function A:b()
        local B = {}
        function B:c(x) return "c:" .. x end
        return B
    end
    return A
end
print("c9:", makeA():b():c("hi"))

-- 10. call chain with multi-return into args of next call
local function m() return 1, 2, 3 end
local function add(a, b, c) return (a or 0) + (b or 0) + (c or 0) end
print("c10:", add(m()))           -- spread call as args
print("c11:", add(0, m()))        -- spread call as last of multiple

-- 12. mcall whose obj is itself a mcall result
local outer = {}
function outer:get()
    return { val = function(self, x) return "v" .. x end }
end
print("c12:", outer:get():val("Z"))

-- 13. method call on global table with `:` on table-typed local
local M = { say = function(self, w) return "s:" .. w end }
print("c13:", M:say("ok"))

-- 14. table-literal containing many mcalls (last one with inner spread)
local big = {
    obj:double(1),
    obj:double(2),
    obj:identity(many()),  -- last with inner spread
}
print("c14:", #big, big[#big])

-- 15. mcall, return value used as fn (should error in user code, not us)
-- Skip: that's user error.

print("COMBOS DONE")
