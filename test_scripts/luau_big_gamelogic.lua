-- BIG GAME LOGIC TEST: Roblox-style patterns, complex data structures,
-- coroutines (via wrap), deep recursion, string interp, bitwise via floor-div,
-- compound ops, continue, if-expr, type annotations, error handling, etc.

local typeof = typeof or type

-- ── Polyfill bit ops via floor-div ──────────────────────────────────────────
local function band(a: number, b: number): number
    local result = 0
    local bit = 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then
            result += bit
        end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
        bit *= 2
    end
    return result
end

local function bor(a: number, b: number): number
    local result = 0
    local bit = 1
    while a > 0 or b > 0 do
        if a % 2 == 1 or b % 2 == 1 then
            result += bit
        end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
        bit *= 2
    end
    return result
end

local function bxor(a: number, b: number): number
    local result = 0
    local bit = 1
    while a > 0 or b > 0 do
        if (a % 2) ~= (b % 2) then
            result += bit
        end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
        bit *= 2
    end
    return result
end

local function lshift(a: number, n: number): number
    return math.floor(a) * (2 ^ n)
end

local function rshift(a: number, n: number): number
    return math.floor(a / (2 ^ n))
end

print("bitops:", band(0b1100, 0b1010), bor(0b1100, 0b1010), bxor(0b1100, 0b1010))
print("shifts:", lshift(1, 4), rshift(256, 3))

-- ── Enum-like flags ─────────────────────────────────────────────────────────
type Flags = number

local FLAG_VISIBLE   : Flags = lshift(1, 0)
local FLAG_COLLIDABLE: Flags = lshift(1, 1)
local FLAG_STATIC    : Flags = lshift(1, 2)
local FLAG_TRIGGER   : Flags = lshift(1, 3)
local FLAG_NETWORKED : Flags = lshift(1, 4)

local function hasFlag(flags: Flags, flag: Flags): boolean
    return band(flags, flag) ~= 0
end

local function setFlag(flags: Flags, flag: Flags): Flags
    return bor(flags, flag)
end

local function clearFlag(flags: Flags, flag: Flags): Flags
    return band(flags, bxor(flags, flag))
end

-- ── Entity system ────────────────────────────────────────────────────────────
type ComponentId = string
type EntityId = number

type Transform = { px: number, py: number, pz: number,
                   rx: number, ry: number, rz: number,
                   sx: number, sy: number, sz: number }

type Rigidbody = { mass: number, vx: number, vy: number, vz: number,
                   drag: number, useGravity: boolean }

type Health = { current: number, max: number, regenRate: number? }

type Entity = {
    id: EntityId,
    name: string,
    flags: Flags,
    components: {[ComponentId]: any},
    tags: {[string]: boolean},
}

local EntityManager = {}
EntityManager.__index = EntityManager

function EntityManager.new()
    return setmetatable({
        _nextId = 1,
        _entities = {} :: {[EntityId]: Entity},
        _byTag = {} :: {[string]: {EntityId}},
    }, EntityManager)
end

function EntityManager:create(name: string, flags: Flags?): Entity
    local id = self._nextId
    self._nextId += 1
    local e: Entity = {
        id = id,
        name = name,
        flags = flags or 0,
        components = {},
        tags = {},
    }
    self._entities[id] = e
    return e
end

function EntityManager:addComponent(e: Entity, cid: ComponentId, data: any)
    e.components[cid] = data
end

function EntityManager:getComponent(e: Entity, cid: ComponentId): any
    return e.components[cid]
end

function EntityManager:tag(e: Entity, tag: string)
    e.tags[tag] = true
    if not self._byTag[tag] then self._byTag[tag] = {} end
    local t = self._byTag[tag]
    t[#t + 1] = e.id
end

function EntityManager:getByTag(tag: string): {Entity}
    local ids = self._byTag[tag]
    if not ids then return {} end
    local out = {}
    for _, id in ipairs(ids) do
        local e = self._entities[id]
        if e then out[#out + 1] = e end
    end
    return out
end

function EntityManager:destroy(e: Entity)
    self._entities[e.id] = nil
    for tag in e.tags do
        local ids = self._byTag[tag]
        if ids then
            for i = #ids, 1, -1 do
                if ids[i] == e.id then
                    table.remove(ids, i)
                end
            end
        end
    end
end

function EntityManager:count(): number
    local n = 0
    for _ in self._entities do n += 1 end
    return n
end

-- ── Physics step ─────────────────────────────────────────────────────────────
local GRAVITY = -9.81

local function physicsStep(transform: Transform, rb: Rigidbody, dt: number)
    if rb.useGravity then
        rb.vy += GRAVITY * dt
    end
    rb.vx *= (1 - rb.drag * dt)
    rb.vy *= (1 - rb.drag * dt)
    rb.vz *= (1 - rb.drag * dt)
    transform.px += rb.vx * dt
    transform.py += rb.vy * dt
    transform.pz += rb.vz * dt
end

-- ── Health system ────────────────────────────────────────────────────────────
local function damage(h: Health, amount: number): boolean
    h.current -= amount
    if h.current < 0 then h.current = 0 end
    return h.current <= 0
end

local function heal(h: Health, amount: number)
    h.current += amount
    if h.current > h.max then h.current = h.max end
end

local function regen(h: Health, dt: number)
    if h.regenRate and h.current < h.max then
        h.current = math.min(h.max, h.current + h.regenRate * dt)
    end
end

-- ── Pathfinding (BFS) ────────────────────────────────────────────────────────
type Grid = {{boolean}}
type Pos = { r: number, c: number }

local function bfsPath(grid: Grid, start: Pos, goal: Pos): {Pos}?
    local rows = #grid
    local cols = #grid[1]
    local visited: {[string]: boolean} = {}
    local prev: {[string]: string?} = {}
    local queue: {Pos} = { start }
    local head = 1

    local function key(p: Pos): string
        return `{p.r},{p.c}`
    end

    visited[key(start)] = true
    prev[key(start)] = nil

    local dirs = {{0,1},{0,-1},{1,0},{-1,0}}

    while head <= #queue do
        local cur = queue[head]
        head += 1

        if cur.r == goal.r and cur.c == goal.c then
            local path: {Pos} = {}
            local k: string? = key(goal)
            while k ~= nil do
                local r, c = k:match("(%d+),(%d+)")
                table.insert(path, 1, { r = tonumber(r), c = tonumber(c) })
                k = prev[k]
            end
            return path
        end

        for _, d in ipairs(dirs) do
            local nr = cur.r + d[1]
            local nc = cur.c + d[2]
            if nr >= 1 and nr <= rows and nc >= 1 and nc <= cols
               and grid[nr][nc]
               and not visited[`{nr},{nc}`]
            then
                visited[`{nr},{nc}`] = true
                prev[`{nr},{nc}`] = key(cur)
                queue[#queue + 1] = { r = nr, c = nc }
            end
        end
    end

    return nil
end

-- ── Inventory system ─────────────────────────────────────────────────────────
type ItemId = string
type Item = { id: ItemId, name: string, weight: number, value: number, stackable: boolean }
type Slot = { item: Item, count: number }

local Inventory = {}
Inventory.__index = Inventory

function Inventory.new(maxWeight: number)
    return setmetatable({
        slots = {} :: {Slot},
        maxWeight = maxWeight,
        _currentWeight = 0,
    }, Inventory)
end

function Inventory:currentWeight(): number
    return self._currentWeight
end

function Inventory:add(item: Item, count: number?): boolean
    count = count or 1
    local totalW = item.weight * count
    if self._currentWeight + totalW > self.maxWeight then
        return false
    end
    if item.stackable then
        for _, slot in ipairs(self.slots) do
            if slot.item.id == item.id then
                slot.count += count
                self._currentWeight += totalW
                return true
            end
        end
    end
    self.slots[#self.slots + 1] = { item = item, count = count }
    self._currentWeight += totalW
    return true
end

function Inventory:remove(itemId: ItemId, count: number?): boolean
    count = count or 1
    for i, slot in ipairs(self.slots) do
        if slot.item.id == itemId then
            if slot.count < count then return false end
            slot.count -= count
            self._currentWeight -= slot.item.weight * count
            if slot.count == 0 then
                table.remove(self.slots, i)
            end
            return true
        end
    end
    return false
end

function Inventory:totalValue(): number
    local total = 0
    for _, slot in ipairs(self.slots) do
        total += slot.item.value * slot.count
    end
    return total
end

function Inventory:listContents(): string
    if #self.slots == 0 then return "(empty)" end
    local parts = {}
    for _, slot in ipairs(self.slots) do
        parts[#parts + 1] = `{slot.item.name}x{slot.count}`
    end
    return table.concat(parts, ", ")
end

-- ── Quest system ─────────────────────────────────────────────────────────────
type QuestState = "inactive" | "active" | "completed" | "failed"

type Objective = {
    desc: string,
    target: number,
    progress: number,
    done: boolean,
}

type Quest = {
    id: string,
    title: string,
    state: QuestState,
    objectives: {Objective},
    reward: number,
}

local function makeQuest(id: string, title: string, objectives: {Objective}, reward: number): Quest
    return { id = id, title = title, state = "inactive", objectives = objectives, reward = reward }
end

local function questProgress(q: Quest, objIdx: number, amount: number): boolean
    local obj = q.objectives[objIdx]
    if not obj or obj.done then return false end
    obj.progress += amount
    if obj.progress >= obj.target then
        obj.progress = obj.target
        obj.done = true
    end
    local allDone = true
    for _, o in ipairs(q.objectives) do
        if not o.done then allDone = false; break end
    end
    if allDone then q.state = "completed" end
    return allDone
end

-- ── Dialogue tree ────────────────────────────────────────────────────────────
type DialogueNode = {
    id: string,
    text: string,
    choices: {[string]: string},
}

local function makeDialogueTree(nodes: {DialogueNode}): {[string]: DialogueNode}
    local tree: {[string]: DialogueNode} = {}
    for _, n in ipairs(nodes) do
        tree[n.id] = n
    end
    return tree
end

local function runDialogue(tree: {[string]: DialogueNode}, startId: string, path: {string}): {string}
    local log: {string} = {}
    local current = tree[startId]
    local step = 1
    while current do
        log[#log + 1] = current.text
        local choice = path[step]
        if not choice then break end
        local nextId = current.choices[choice]
        if not nextId then break end
        current = tree[nextId]
        step += 1
    end
    return log
end

-- ── Tween/animation ──────────────────────────────────────────────────────────
type EasingFn = (t: number) -> number

local Easing = {}
function Easing.linear(t: number): number return t end
function Easing.quadIn(t: number): number return t * t end
function Easing.quadOut(t: number): number return t * (2 - t) end
function Easing.quadInOut(t: number): number
    return if t < 0.5 then 2 * t * t else -1 + (4 - 2*t) * t
end
function Easing.cubicIn(t: number): number return t * t * t end
function Easing.cubicOut(t: number): number
    local u = t - 1; return u * u * u + 1
end
function Easing.bounceOut(t: number): number
    if t < 1/2.75 then
        return 7.5625 * t * t
    elseif t < 2/2.75 then
        t -= 1.5/2.75; return 7.5625 * t * t + 0.75
    elseif t < 2.5/2.75 then
        t -= 2.25/2.75; return 7.5625 * t * t + 0.9375
    else
        t -= 2.625/2.75; return 7.5625 * t * t + 0.984375
    end
end

local function tween(from: number, to: number, duration: number, easing: EasingFn, steps: number): {number}
    local out: {number} = {}
    for i = 0, steps do
        local t = easing(i / steps)
        out[i + 1] = from + (to - from) * t
    end
    return out
end

-- ── JSON-lite serializer ─────────────────────────────────────────────────────
local function jsonLite(v: any, indent: number?): string
    indent = indent or 0
    local t = typeof(v)
    if t == "nil" then
        return "null"
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "number" then
        return tostring(v)
    elseif t == "string" then
        return '"' .. v:gsub('"', '\\"'):gsub("\n", "\\n") .. '"'
    elseif t == "table" then
        local isArr = true
        local n = 0
        for k in v do
            n += 1
            if typeof(k) ~= "number" or k ~= math.floor(k) or k < 1 then
                isArr = false; break
            end
        end
        isArr = isArr and n == #v
        local pad = string.rep("  ", indent + 1)
        local endPad = string.rep("  ", indent)
        if isArr then
            if #v == 0 then return "[]" end
            local parts = {}
            for _, item in ipairs(v) do
                parts[#parts + 1] = pad .. jsonLite(item, indent + 1)
            end
            return "[\n" .. table.concat(parts, ",\n") .. "\n" .. endPad .. "]"
        else
            local parts = {}
            local keys = {}
            for k in v do keys[#keys + 1] = k end
            table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
            for _, k in ipairs(keys) do
                parts[#parts + 1] = pad .. '"' .. tostring(k) .. '": ' .. jsonLite(v[k], indent + 1)
            end
            if #parts == 0 then return "{}" end
            return "{\n" .. table.concat(parts, ",\n") .. "\n" .. endPad .. "}"
        end
    end
    return '"[unsupported]"'
end

-- ── Coroutine-like generator via closures ─────────────────────────────────────
local function range(from: number, to: number, step: number?)
    step = step or 1
    local i = from - step
    return function(): number?
        i += step
        if i > to then return nil end
        return i
    end
end

local function take(gen, n: number): {any}
    local out = {}
    for i = 1, n do
        local v = gen()
        if v == nil then break end
        out[i] = v
    end
    return out
end

local function enumerate(t: {any})
    local i = 0
    return function()
        i += 1
        if i <= #t then return i, t[i] end
    end
end

-- ── Priority queue (min-heap) ────────────────────────────────────────────────
local function makePQ()
    local heap: {{priority: number, value: any}} = {}

    local function swap(i, j)
        heap[i], heap[j] = heap[j], heap[i]
    end

    local function up(i: number)
        while i > 1 do
            local parent = i // 2
            if heap[parent].priority > heap[i].priority then
                swap(parent, i)
                i = parent
            else
                break
            end
        end
    end

    local function down(i: number)
        local n = #heap
        while true do
            local left = 2 * i
            local right = 2 * i + 1
            local smallest = i
            if left <= n and heap[left].priority < heap[smallest].priority then
                smallest = left
            end
            if right <= n and heap[right].priority < heap[smallest].priority then
                smallest = right
            end
            if smallest == i then break end
            swap(i, smallest)
            i = smallest
        end
    end

    return {
        push = function(priority: number, value: any)
            heap[#heap + 1] = { priority = priority, value = value }
            up(#heap)
        end,
        pop = function(): any?
            if #heap == 0 then return nil end
            local top = heap[1].value
            heap[1] = heap[#heap]
            heap[#heap] = nil
            if #heap > 0 then down(1) end
            return top
        end,
        peek = function(): any?
            return heap[1] and heap[1].value
        end,
        size = function(): number
            return #heap
        end,
    }
end

-- ════════════════════════════════════════════════════════════════════════════
-- RUN TESTS
-- ════════════════════════════════════════════════════════════════════════════

-- Entity system
do
    local em = EntityManager.new()
    local player = em:create("Player", setFlag(setFlag(FLAG_VISIBLE, FLAG_COLLIDABLE), FLAG_NETWORKED))
    local enemy  = em:create("Enemy",  setFlag(FLAG_VISIBLE, FLAG_COLLIDABLE))
    local trigger = em:create("Trigger", FLAG_TRIGGER)

    em:addComponent(player, "transform", { px=0, py=5, pz=0, rx=0, ry=0, rz=0, sx=1, sy=1, sz=1 })
    em:addComponent(player, "health",    { current=100, max=100, regenRate=2 })
    em:addComponent(player, "rigidbody", { mass=70, vx=0, vy=0, vz=0, drag=0.1, useGravity=true })

    em:addComponent(enemy, "transform",  { px=10, py=0, pz=0, rx=0, ry=0, rz=0, sx=1, sy=1, sz=1 })
    em:addComponent(enemy, "health",     { current=50, max=50, regenRate=0 })

    em:tag(player, "player")
    em:tag(enemy,  "hostile")
    em:tag(trigger, "trigger")

    print("entities:", em:count())
    print("player flags visible:", hasFlag(player.flags, FLAG_VISIBLE))
    print("player flags networked:", hasFlag(player.flags, FLAG_NETWORKED))
    print("trigger flag:", hasFlag(trigger.flags, FLAG_TRIGGER))

    local players = em:getByTag("player")
    print("tagged player:", players[1] and players[1].name)

    local tf: Transform = em:getComponent(player, "transform")
    local rb: Rigidbody = em:getComponent(player, "rigidbody")
    for _ = 1, 10 do
        physicsStep(tf, rb, 0.016)
    end
    print(`player pos after 10 steps: py={string.format("%.3f", tf.py)}`)

    local hp: Health = em:getComponent(player, "health")
    damage(hp, 30)
    print("player hp after damage:", hp.current)
    heal(hp, 10)
    print("player hp after heal:", hp.current)
    regen(hp, 5)
    print("player hp after regen:", hp.current)

    local dead = damage(hp, 999)
    print("player dead:", dead, hp.current)

    em:destroy(trigger)
    print("entities after destroy:", em:count())
end

-- Physics
do
    local tf: Transform = { px=0, py=100, pz=0, rx=0, ry=0, rz=0, sx=1, sy=1, sz=1 }
    local rb: Rigidbody = { mass=1, vx=5, vy=0, vz=0, drag=0.05, useGravity=true }
    for _ = 1, 30 do
        physicsStep(tf, rb, 0.1)
        if tf.py <= 0 then
            tf.py = 0; rb.vy = 0
            break
        end
    end
    print(`physics final: px={string.format("%.2f",tf.px)} py={string.format("%.2f",tf.py)}`)
end

-- Inventory
do
    local sword  : Item = { id="sword",  name="Iron Sword",  weight=3,   value=100, stackable=false }
    local potion : Item = { id="potion", name="HP Potion",   weight=0.5, value=25,  stackable=true  }
    local arrow  : Item = { id="arrow",  name="Arrow",       weight=0.1, value=2,   stackable=true  }
    local boulder: Item = { id="rock",   name="Big Boulder", weight=50,  value=0,   stackable=false }

    local inv = Inventory.new(20)
    print("add sword:", inv:add(sword))
    print("add 10 potions:", inv:add(potion, 10))
    print("add boulder (should fail):", inv:add(boulder))
    print("add 15 arrows:", inv:add(arrow, 15))
    print("inv weight:", inv:currentWeight())
    print("inv value:", inv:totalValue())
    print("inv contents:", inv:listContents())
    print("remove 5 potions:", inv:remove("potion", 5))
    print("inv contents:", inv:listContents())
end

-- BFS pathfinding
do
    local grid: Grid = {
        {true,  true,  true,  false, true },
        {true,  false, true,  false, true },
        {true,  false, true,  true,  true },
        {true,  true,  true,  false, true },
        {false, false, true,  true,  true },
    }
    local path = bfsPath(grid, {r=1, c=1}, {r=5, c=5})
    if path then
        print("bfs path len:", #path)
        print("bfs start:", path[1].r, path[1].c)
        print("bfs end:", path[#path].r, path[#path].c)
    else
        print("bfs: no path")
    end
end

-- Quest system
do
    local q = makeQuest("q1", "Slay 3 Goblins", {
        { desc="Kill goblins", target=3, progress=0, done=false },
        { desc="Collect loot", target=1, progress=0, done=false },
    }, 500)
    q.state = "active"
    print("quest:", q.title, q.state)
    questProgress(q, 1, 2)
    print("quest obj1 progress:", q.objectives[1].progress, q.objectives[1].done)
    questProgress(q, 1, 1)
    questProgress(q, 2, 1)
    print("quest state after complete:", q.state)
    print("quest reward:", q.reward)
end

-- Dialogue tree
do
    local tree = makeDialogueTree({
        { id="root",  text="Hello adventurer! What brings you here?",
          choices = { ["quest"]="quest_offer", ["trade"]="trade_intro", ["bye"]="farewell" } },
        { id="quest_offer", text="I have a task that needs doing...",
          choices = { ["accept"]="quest_accept", ["decline"]="root" } },
        { id="quest_accept", text="Excellent! Return when it is done.",
          choices = {} },
        { id="trade_intro", text="I have fine wares if you have coin.",
          choices = { ["bye"]="farewell" } },
        { id="farewell", text="Safe travels!",
          choices = {} },
    })
    local log = runDialogue(tree, "root", {"quest", "accept"})
    for _, line in ipairs(log) do
        print("dialogue:", line)
    end
end

-- Tweens / easing
do
    local tweenLinear = tween(0, 100, 1, Easing.linear, 4)
    local tweenBounce = tween(0, 100, 1, Easing.bounceOut, 4)
    local tweenQuad   = tween(0, 100, 1, Easing.quadInOut, 4)
    print("tween linear:", tweenLinear[1], tweenLinear[3], tweenLinear[5])
    print("tween bounce:", string.format("%.2f", tweenBounce[5]))
    print("tween quad:", string.format("%.2f", tweenQuad[3]))
end

-- JSON lite
do
    local data = {
        name = "Hero",
        level = 42,
        alive = true,
        stats = { hp = 100, mp = 50 },
        skills = { "fireball", "dash", "heal" },
    }
    local json = jsonLite(data)
    print("json snippet:", json:sub(1, 40))
end

-- Generator / range
do
    local r = range(1, 20, 3)
    local vals = take(r, 10)
    print("range:", vals[1], vals[2], vals[3], vals[4], vals[5])

    local fruits = {"apple", "banana", "cherry", "date"}
    for i, v in enumerate(fruits) do
        if i == 3 then continue end
        print(`fruit[{i}] = {v}`)
    end
end

-- Priority queue
do
    local pq = makePQ()
    pq.push(5,  "low priority")
    pq.push(1,  "urgent")
    pq.push(3,  "normal")
    pq.push(2,  "high priority")
    pq.push(10, "background task")
    print("pq size:", pq.size())
    local order = {}
    while pq.size() > 0 do
        order[#order + 1] = pq.pop()
    end
    print("pq order:", order[1], order[2], order[3])
end

-- Compound op stress + continue + if-expr
do
    local total = 0
    local skipped = 0
    for i = 1, 100 do
        if i % 7 == 0 then
            skipped += 1
            continue
        end
        total += i
        total //= 1
    end
    print("compound stress total:", total, "skipped:", skipped)
end

-- Deep recursion (Ackermann small values)
do
    local function ack(m: number, n: number): number
        if m == 0 then return n + 1 end
        if n == 0 then return ack(m - 1, 1) end
        return ack(m - 1, ack(m, n - 1))
    end
    print("ack(2,5):", ack(2, 5))
    print("ack(3,4):", ack(3, 4))
end

-- Upvalue mutation across closures
do
    local function makeCounter(init: number)
        local n = init
        local function inc(by: number?) n += (by or 1) end
        local function dec(by: number?) n -= (by or 1) end
        local function get() return n end
        local function reset() n = init end
        return inc, dec, get, reset
    end
    local inc, dec, get, reset = makeCounter(100)
    inc(); inc(5); dec(3)
    print("counter upval:", get())
    reset()
    print("counter reset:", get())
end

-- String interpolation stress
do
    local function describe(name: string, hp: number, mp: number, alive: boolean): string
        local status = if alive then "alive" else "dead"
        return `{name} [{status}] HP={hp}/{100} MP={mp}/{50} ratio={string.format("%.1f", hp/100*100)}%`
    end
    print(describe("Warrior", 75, 30, true))
    print(describe("Mage", 0, 50, false))

    local parts = {}
    for i = 1, 5 do
        parts[i] = `chunk_{i}={i*i}`
    end
    print(table.concat(parts, " | "))
end

-- Vararg spread in tables + multi-return
do
    local function multiStats(name: string): (number, number, number)
        local h = #name
        return h * 10, h * 5, h
    end

    local function packAll(...): {any}
        return {...}
    end

    local hp, mp, lvl = multiStats("Archer")
    print(`Archer stats: hp={hp} mp={mp} lvl={lvl}`)

    local all = packAll(multiStats("Mage"))
    print("packed:", all[1], all[2], all[3])

    local tbl = { 0, multiStats("Rogue") }
    print("tbl spread:", tbl[1], tbl[2], tbl[3], tbl[4])
end

-- Generalized for-in on plain table
do
    local scores: {[string]: number} = {
        Alice = 98, Bob = 74, Carol = 88, Dave = 61, Eve = 95
    }
    local sorted = {}
    for name in scores do
        sorted[#sorted + 1] = name
    end
    table.sort(sorted)
    local pass, fail = 0, 0
    for _, name in ipairs(sorted) do
        local score = scores[name]
        local grade = if score >= 90 then "A"
                      elseif score >= 80 then "B"
                      elseif score >= 70 then "C"
                      else "F"
        if grade == "F" then fail += 1; continue end
        pass += 1
        print(`{name}: {score} -> {grade}`)
    end
    print(`pass={pass} fail={fail}`)
end

-- Numeric literals stress
do
    local a = 1_000_000
    local b = 0xFF_FF_FF
    local c = 0b10110100
    local d = 3.14_15_92
    print("num literals:", a, b, c, string.format("%.6f", d))
    local e = a // 7
    local f = b // 0xFF
    print("floordiv:", e, f)
end

print("BIG GAME LOGIC TEST DONE")
