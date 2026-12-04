-- BIG OOP TEST: metatables, closures, generics, type annotations,
-- compound ops, continue, if-expr, string interp, floor-div, varargs,
-- generalized iteration, nested method calls, multi-return, do-blocks.

type Vec2 = { x: number, y: number }
type Vec3 = { x: number, y: number, z: number }
type Rect = { pos: Vec2, size: Vec2 }
type Color = { r: number, g: number, b: number, a: number? }

-- ── Vec2 class ──────────────────────────────────────────────────────────────
local Vec2Class = {}
Vec2Class.__index = Vec2Class

function Vec2Class.new(x: number, y: number): Vec2
    return setmetatable({ x = x, y = y }, Vec2Class)
end

function Vec2Class:length(): number
    return math.sqrt(self.x * self.x + self.y * self.y)
end

function Vec2Class:__add(other)
    return Vec2Class.new(self.x + other.x, self.y + other.y)
end

function Vec2Class:__sub(other)
    return Vec2Class.new(self.x - other.x, self.y - other.y)
end

function Vec2Class:__tostring(): string
    return `Vec2({self.x}, {self.y})`
end

function Vec2Class:dot(other): number
    return self.x * other.x + self.y * other.y
end

function Vec2Class:normalize()
    local len = self:length()
    if len == 0 then return Vec2Class.new(0, 0) end
    return Vec2Class.new(self.x / len, self.y / len)
end

function Vec2Class:scale(s: number)
    return Vec2Class.new(self.x * s, self.y * s)
end

-- ── Vec3 class ──────────────────────────────────────────────────────────────
local Vec3Class = {}
Vec3Class.__index = Vec3Class

function Vec3Class.new(x: number, y: number, z: number)
    return setmetatable({ x = x, y = y, z = z }, Vec3Class)
end

function Vec3Class:length(): number
    return math.sqrt(self.x^2 + self.y^2 + self.z^2)
end

function Vec3Class:cross(other)
    return Vec3Class.new(
        self.y * other.z - self.z * other.y,
        self.z * other.x - self.x * other.z,
        self.x * other.y - self.y * other.x
    )
end

function Vec3Class:__tostring(): string
    return `Vec3({self.x}, {self.y}, {self.z})`
end

-- ── Generic Stack ────────────────────────────────────────────────────────────
local function makeStack<T>()
    local data: {T} = {}
    local size = 0
    return {
        push = function(v: T)
            size += 1
            data[size] = v
        end,
        pop = function(): T?
            if size == 0 then return nil end
            local v = data[size]
            data[size] = nil
            size -= 1
            return v
        end,
        peek = function(): T?
            return data[size]
        end,
        isEmpty = function(): boolean
            return size == 0
        end,
        len = function(): number
            return size
        end,
        toArray = function(): {T}
            local out = {}
            for i = 1, size do
                out[i] = data[i]
            end
            return out
        end,
    }
end

-- ── Generic Queue ────────────────────────────────────────────────────────────
local function makeQueue<T>()
    local data: {T} = {}
    local head = 1
    local tail = 0
    return {
        enqueue = function(v: T)
            tail += 1
            data[tail] = v
        end,
        dequeue = function(): T?
            if head > tail then return nil end
            local v = data[head]
            data[head] = nil
            head += 1
            return v
        end,
        size = function(): number
            return tail - head + 1
        end,
    }
end

-- ── Event emitter ────────────────────────────────────────────────────────────
local function makeEmitter()
    local listeners: {[string]: {(any) -> ()}} = {}
    return {
        on = function(event: string, cb: (any) -> ())
            if not listeners[event] then listeners[event] = {} end
            local t = listeners[event]
            t[#t + 1] = cb
        end,
        emit = function(event: string, data: any)
            local cbs = listeners[event]
            if not cbs then return end
            for _, cb in ipairs(cbs) do
                cb(data)
            end
        end,
        off = function(event: string)
            listeners[event] = nil
        end,
    }
end

-- ── Functional helpers ───────────────────────────────────────────────────────
local function map<T, U>(t: {T}, fn: (T, number) -> U): {U}
    local out: {U} = {}
    for i, v in ipairs(t) do
        out[i] = fn(v, i)
    end
    return out
end

local function filter<T>(t: {T}, pred: (T) -> boolean): {T}
    local out: {T} = {}
    for _, v in ipairs(t) do
        if pred(v) then
            out[#out + 1] = v
        end
    end
    return out
end

local function reduce<T, U>(t: {T}, fn: (U, T) -> U, init: U): U
    local acc = init
    for _, v in ipairs(t) do
        acc = fn(acc, v)
    end
    return acc
end

local function zip<A, B>(a: {A}, b: {B}): {{any}}
    local out = {}
    local len = if #a < #b then #a else #b
    for i = 1, len do
        out[i] = { a[i], b[i] }
    end
    return out
end

local function flatten<T>(t: {{T}}): {T}
    local out: {T} = {}
    for _, inner in ipairs(t) do
        for _, v in ipairs(inner) do
            out[#out + 1] = v
        end
    end
    return out
end

-- ── Matrix (2D array with OOP) ───────────────────────────────────────────────
local Matrix = {}
Matrix.__index = Matrix

function Matrix.new(rows: number, cols: number, fill: number?)
    local data = {}
    for r = 1, rows do
        data[r] = {}
        for c = 1, cols do
            data[r][c] = fill or 0
        end
    end
    return setmetatable({ data = data, rows = rows, cols = cols }, Matrix)
end

function Matrix:get(r: number, c: number): number
    return self.data[r][c]
end

function Matrix:set(r: number, c: number, v: number)
    self.data[r][c] = v
end

function Matrix:multiply(other)
    assert(self.cols == other.rows, "dimension mismatch")
    local result = Matrix.new(self.rows, other.cols)
    for i = 1, self.rows do
        for j = 1, other.cols do
            local sum = 0
            for k = 1, self.cols do
                sum += self.data[i][k] * other.data[k][j]
            end
            result.data[i][j] = sum
        end
    end
    return result
end

function Matrix:transpose()
    local t = Matrix.new(self.cols, self.rows)
    for i = 1, self.rows do
        for j = 1, self.cols do
            t.data[j][i] = self.data[i][j]
        end
    end
    return t
end

function Matrix:trace(): number
    assert(self.rows == self.cols, "trace requires square matrix")
    local sum = 0
    for i = 1, self.rows do
        sum += self.data[i][i]
    end
    return sum
end

function Matrix:__tostring(): string
    local rows = {}
    for i = 1, self.rows do
        local cols = {}
        for j = 1, self.cols do
            cols[j] = tostring(self.data[i][j])
        end
        rows[i] = table.concat(cols, "\t")
    end
    return table.concat(rows, "\n")
end

-- ── LRU Cache ────────────────────────────────────────────────────────────────
local function makeLRU<K, V>(capacity: number)
    local cache: {[K]: V} = {}
    local order: {K} = {}
    local count = 0
    return {
        get = function(k: K): V?
            return cache[k]
        end,
        set = function(k: K, v: V)
            if cache[k] == nil then
                if count >= capacity then
                    local oldest = table.remove(order, 1)
                    cache[oldest] = nil
                    count -= 1
                end
                count += 1
                order[#order + 1] = k
            end
            cache[k] = v
        end,
        size = function(): number
            return count
        end,
    }
end

-- ── Number utilities ─────────────────────────────────────────────────────────
local function clamp(v: number, lo: number, hi: number): number
    return if v < lo then lo elseif v > hi then hi else v
end

local function lerp(a: number, b: number, t: number): number
    return a + (b - a) * t
end

local function isPrime(n: number): boolean
    if n < 2 then return false end
    if n == 2 then return true end
    if n % 2 == 0 then return false end
    local i = 3
    while i * i <= n do
        if n % i == 0 then return false end
        i += 2
    end
    return true
end

local function primes(limit: number): {number}
    local out: {number} = {}
    for n = 2, limit do
        if isPrime(n) then
            out[#out + 1] = n
        end
    end
    return out
end

local function fib(n: number): number
    if n <= 1 then return n end
    local a, b = 0, 1
    for _ = 2, n do
        a, b = b, a + b
    end
    return b
end

local function gcd(a: number, b: number): number
    while b ~= 0 do
        a, b = b, a % b
    end
    return a
end

local function lcm(a: number, b: number): number
    return (a * b) // gcd(a, b)
end

-- ── String utilities ─────────────────────────────────────────────────────────
local function splitStr(s: string, sep: string): {string}
    local parts: {string} = {}
    local pattern = "([^" .. sep .. "]+)"
    for part in s:gmatch(pattern) do
        parts[#parts + 1] = part
    end
    return parts
end

local function trim(s: string): string
    return s:match("^%s*(.-)%s*$")
end

local function startsWith(s: string, prefix: string): boolean
    return s:sub(1, #prefix) == prefix
end

local function endsWith(s: string, suffix: string): boolean
    return suffix == "" or s:sub(-#suffix) == suffix
end

local function padLeft(s: string, width: number, ch: string?): string
    ch = ch or " "
    while #s < width do
        s = ch .. s
    end
    return s
end

-- ── State machine ────────────────────────────────────────────────────────────
type State = string
type Transition = { from: State, to: State, on: string }

local function makeStateMachine(initial: State, transitions: {Transition})
    local state = initial
    local tmap: {[string]: {[string]: State}} = {}
    for _, tr in ipairs(transitions) do
        if not tmap[tr.from] then tmap[tr.from] = {} end
        tmap[tr.from][tr.on] = tr.to
    end
    return {
        fire = function(event: string): boolean
            local targets = tmap[state]
            if not targets then return false end
            local next = targets[event]
            if not next then return false end
            state = next
            return true
        end,
        getState = function(): State
            return state
        end,
    }
end

-- ════════════════════════════════════════════════════════════════════════════
-- RUN TESTS
-- ════════════════════════════════════════════════════════════════════════════

-- Vec2 tests
do
    local a = Vec2Class.new(3, 4)
    local b = Vec2Class.new(1, 2)
    print("vec2 length:", a:length())
    local c = a + b
    print("vec2 add:", c.x, c.y)
    local d = a - b
    print("vec2 sub:", d.x, d.y)
    print("vec2 dot:", a:dot(b))
    local n = a:normalize()
    print("vec2 normalize:", string.format("%.4f", n:length()))
    print("vec2 scale:", a:scale(2).x, a:scale(2).y)
end

-- Vec3 tests
do
    local u = Vec3Class.new(1, 0, 0)
    local v = Vec3Class.new(0, 1, 0)
    local w = u:cross(v)
    print("vec3 cross:", w.x, w.y, w.z)
    print("vec3 len:", Vec3Class.new(1,2,3):length())
end

-- Stack tests
do
    local st = makeStack()
    st.push(10)
    st.push(20)
    st.push(30)
    print("stack len:", st.len())
    print("stack pop:", st.pop())
    print("stack peek:", st.peek())
    local arr = st.toArray()
    print("stack arr:", arr[1], arr[2])
end

-- Queue tests
do
    local q = makeQueue()
    q.enqueue("a")
    q.enqueue("b")
    q.enqueue("c")
    print("queue size:", q.size())
    print("queue deq:", q.dequeue(), q.dequeue())
    print("queue size after:", q.size())
end

-- Emitter tests
do
    local em = makeEmitter()
    local log = {}
    em.on("data", function(d) log[#log+1] = d end)
    em.on("data", function(d) log[#log+1] = d * 2 end)
    em.emit("data", 7)
    print("emitter:", log[1], log[2])
    em.off("data")
    em.emit("data", 99)
    print("emitter after off:", #log)
end

-- Functional tests
do
    local nums = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10}
    local doubled = map(nums, function(v, _) return v * 2 end)
    local evens = filter(nums, function(v) return v % 2 == 0 end)
    local total = reduce(nums, function(a, v) return a + v end, 0)
    print("map:", doubled[1], doubled[10])
    print("filter:", evens[1], evens[#evens])
    print("reduce:", total)
    local zipped = zip({1,2,3}, {"a","b","c"})
    print("zip:", zipped[1][1], zipped[1][2])
    local nested = {{1,2},{3,4},{5,6}}
    local flat = flatten(nested)
    print("flatten:", flat[1], flat[#flat])
end

-- Matrix tests
do
    local A = Matrix.new(2, 3)
    A:set(1,1,1) A:set(1,2,2) A:set(1,3,3)
    A:set(2,1,4) A:set(2,2,5) A:set(2,3,6)
    local B = Matrix.new(3, 2)
    B:set(1,1,7)  B:set(1,2,8)
    B:set(2,1,9)  B:set(2,2,10)
    B:set(3,1,11) B:set(3,2,12)
    local C = A:multiply(B)
    print("matrix mul:", C:get(1,1), C:get(1,2), C:get(2,1), C:get(2,2))
    local At = A:transpose()
    print("matrix T dims:", At.rows, At.cols)
    local Sq = Matrix.new(3, 3, 0)
    for i = 1, 3 do Sq:set(i,i,i*2) end
    print("matrix trace:", Sq:trace())
end

-- LRU tests
do
    local cache = makeLRU(3)
    cache.set("a", 1)
    cache.set("b", 2)
    cache.set("c", 3)
    print("lru size:", cache.size())
    cache.set("d", 4)
    print("lru a evicted:", cache.get("a"))
    print("lru d:", cache.get("d"))
end

-- Number utils
do
    print("clamp:", clamp(15, 0, 10), clamp(-5, 0, 10))
    print("lerp:", lerp(0, 100, 0.25))
    local p = primes(30)
    print("primes:", p[1], p[2], p[3], p[#p])
    print("fib:", fib(10), fib(20))
    print("gcd:", gcd(48, 36))
    print("lcm:", lcm(4, 6))
end

-- String utils
do
    local parts = splitStr("hello,world,foo,bar", ",")
    print("split:", parts[1], parts[2], parts[3], parts[4])
    print("trim:", trim("  hello  "))
    print("startsWith:", startsWith("hello", "hel"))
    print("endsWith:", endsWith("hello", "llo"))
    print("padLeft:", padLeft("42", 6, "0"))
end

-- String interp
do
    local x = 42
    local name = "Luau"
    print(`name={name} x={x} x^2={x*x}`)
    local items = {10, 20, 30}
    for i, v in ipairs(items) do
        if i == 2 then continue end
        print(`item[{i}] = {v}, doubled = {v*2}`)
    end
end

-- Floor division and numeric literals
do
    local big = 1_000_000
    local hex = 0xFF
    local bin = 0b11001100
    print("literals:", big, hex, bin)
    print("floordiv:", big // 7, 17 // 3, -17 // 3)
end

-- State machine
do
    local sm = makeStateMachine("idle", {
        { from = "idle",    on = "start",  to = "running" },
        { from = "running", on = "pause",  to = "paused"  },
        { from = "paused",  on = "resume", to = "running" },
        { from = "running", on = "stop",   to = "idle"    },
        { from = "paused",  on = "stop",   to = "idle"    },
    })
    print("sm:", sm.getState())
    sm.fire("start")
    print("sm:", sm.getState())
    sm.fire("pause")
    print("sm:", sm.getState())
    sm.fire("resume")
    print("sm:", sm.getState())
    sm.fire("stop")
    print("sm:", sm.getState())
end

-- Multi-return + vararg stress
do
    local function multiRet(): (number, string, boolean)
        return 99, "hello", true
    end
    local a, b, c = multiRet()
    print("multiret:", a, b, c)

    local function vsum(...: number): number
        local s = 0
        for _, v in {...} do s += v end
        return s
    end
    print("vsum:", vsum(1,2,3,4,5,6,7,8,9,10))

    local function firstTwo(...): (any, any)
        local t = {...}
        return t[1], t[2]
    end
    local x, y = firstTwo(multiRet())
    print("firstTwo from multiret:", x, y)
end

-- if-expression stress
do
    local function classify(n: number): string
        return if n < 0 then "negative"
               elseif n == 0 then "zero"
               elseif n < 10 then "small"
               elseif n < 100 then "medium"
               else "large"
    end
    for _, v in {-5, 0, 3, 50, 200} do
        print(`classify({v}) = {classify(v)}`)
    end
end

-- Nested closures and upvalue capture
do
    local function counter(start: number, step: number)
        local n = start
        return {
            next  = function() n += step; return n end,
            reset = function() n = start end,
            value = function() return n end,
        }
    end
    local c = counter(0, 5)
    print("counter:", c.next(), c.next(), c.next())
    c.reset()
    print("counter reset:", c.value())

    local function memoize<T, U>(fn: (T) -> U)
        local cache: {[T]: U} = {}
        return function(k: T): U
            if cache[k] == nil then
                cache[k] = fn(k)
            end
            return cache[k]
        end
    end
    local mfib = memoize(function(n: number): number
        if n <= 1 then return n end
        local a, b = 0, 1
        for _ = 2, n do a, b = b, a+b end
        return b
    end)
    print("mfib:", mfib(30), mfib(30))
end

-- do-blocks for scoping
do
    local x = 100
    do
        local x = 200
        do
            local x = 300
            print("inner x:", x)
        end
        print("mid x:", x)
    end
    print("outer x:", x)
end

-- repeat-until
do
    local n = 1
    repeat
        n *= 2
    until n >= 512
    print("repeat:", n)
end

-- Generalized iteration (table as iter)
do
    local t = {alpha = 1, beta = 2, gamma = 3}
    local keys = {}
    for k, _ in t do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    print("geniter keys:", table.concat(keys, ","))
end

print("BIG OOP TEST DONE")
