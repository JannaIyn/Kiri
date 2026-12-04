-- Basic Luau features test
local x: number = 1_000_000
local y: number = 0xFF_FF
local z: number = 0b1010

print("nums:", x, y, z)

-- Floor division
print("//", 7 // 2, -7 // 2)

-- Compound assignment
local a = 10
a += 5
print("+=", a)
a -= 3
print("-=", a)
a *= 2
print("*=", a)
a //= 3
print("//=", a)

local s = "hello"
s ..= " world"
print("..=", s)

-- Type alias
type Point = {x: number, y: number}
type Callback = (x: number) -> number

-- Export type
export type Vec = {[number]: number}

-- Generic function
local function identity<T>(v: T): T
    return v
end
print("generic:", identity(42), identity("str"))

-- Type cast
local n = ("123" :: any) :: string
print("cast:", n)

-- Continue
for i = 1, 5 do
    if i == 3 then continue end
    print("loop", i)
end

-- If expression (Luau)
local label = if x > 100 then "big" else "small"
print("ifexpr:", label)

local nested = if x > 100 then "big" elseif x > 50 then "med" else "small"
print("nested ifexpr:", nested)

print("DONE")
