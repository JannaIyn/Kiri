-- Advanced Luau features
-- typeof is Luau/Roblox built-in; polyfill for plain Lua test environments
local typeof = typeof or type
type Animal = {
    name: string,
    sound: () -> string,
}

type Dog = Animal & {
    breed: string?,
}

type Result<T, E> = {ok: boolean, value: T?, err: E?}

local function makeDog(name: string, breed: string?): Dog
    return {
        name = name,
        breed = breed,
        sound = function() return "woof" end,
    }
end

local d = makeDog("Rex", "Lab")
print(d.name, d.breed, d.sound())

-- Generic with constraints (Luau)
local function map<T, U>(arr: {T}, fn: (T) -> U): {U}
    local out = {}
    for i, v in ipairs(arr) do
        out[i] = fn(v)
    end
    return out
end

local doubled = map({1, 2, 3}, function(x: number): number return x * 2 end)
for _, v in ipairs(doubled) do print(v) end

-- Optional fields
type Config = {
    name: string,
    timeout: number?,
    retries: number?,
}

local c: Config = {name = "test"}
print(c.name, c.timeout)

-- String interp would be Luau ` `, but parser may not support it.
-- Use plain concat instead.
local name: string = "world"
print("hello " .. name)

-- typeof
local function check(v: any)
    return typeof(v)
end
print(check(5), check("x"), check({}))

-- Vararg with type
local function sum(...: number): number
    local t = 0
    for _, v in {...} do
        t += v
    end
    return t
end
print("sum:", sum(1, 2, 3, 4, 5))

-- Compound op on table field
local obj = {count = 0}
obj.count += 10
obj.count *= 2
print("obj.count:", obj.count)

-- Nested compound
local mat = {{1,2},{3,4}}
mat[1][1] += 100
print("mat:", mat[1][1])

print("ADVANCED DONE")
