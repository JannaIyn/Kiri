-- Misc Luau corner cases

-- if-expr inside expression position
local x = 5
local s = "v=" .. (if x > 0 then "pos" else "neg")
print(s)

-- Nested generic
local function pair<A, B>(a: A, b: B): {A | B}
    return {a, b}
end
local p = pair(1, "two")
print(p[1], p[2])

-- Type alias with nested generics
type Map<K, V> = {[K]: V}
type Pair<A, B> = {first: A, second: B}

-- Function type alias  
type Handler = (event: string, data: any) -> ()

local function on(name: string, h: Handler)
    h(name, nil)
end
on("click", function(e: string, d: any) print("got", e) end)

-- Optional with default
local function greet(who: string?): string
    local n = who or "stranger"
    return "hi " .. n
end
print(greet())
print(greet("Bob"))

-- Multiple return with type tuple
local function mr(): (number, string)
    return 1, "x"
end
local a, b = mr()
print(a, b)

print("MISC DONE")
