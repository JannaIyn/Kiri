-- Luau generalized for-in where RHS is a CALL returning a single TABLE.
-- This is the pattern `for _, plr in Players:GetPlayers() do ... end`
-- that was crashing with "attempt to call a table value".

local Players = {}
function Players.GetPlayers()
    return {
        {Name = "Alice"},
        {Name = "Bob"},
        {Name = "Charlie"},
    }
end
function Players:Get()  -- mcall variant
    return Players.GetPlayers()
end

-- (1) plain call returning a table
local seen1 = {}
for _, p in Players.GetPlayers() do
    seen1[#seen1+1] = p.Name
end
print("plain:", table.concat(seen1, ","))

-- (2) method call returning a table
local seen2 = {}
for _, p in Players:Get() do
    seen2[#seen2+1] = p.Name
end
print("mcall:", table.concat(seen2, ","))

-- (3) classic case: pairs(t) (3-return iter triple) must STILL work
local d = {a=1, b=2, c=3}
local count = 0
for _ in pairs(d) do count = count + 1 end
print("pairs count:", count)

-- (4) classic case: ipairs(t)
local arr = {10, 20, 30}
local sum = 0
for _, v in ipairs(arr) do sum = sum + v end
print("ipairs sum:", sum)

-- (5) standalone table (existing ITERWRAP path)
local s3 = {}
for _, p in Players.GetPlayers() do
    s3[#s3+1] = p.Name
end
print("table-direct:", table.concat(s3, ","))

print("OK")
