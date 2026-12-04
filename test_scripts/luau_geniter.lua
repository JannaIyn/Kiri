-- Luau generalized iteration (no ipairs/pairs needed)
local t = {10, 20, 30}
for i, v in t do
    print(i, v)
end

local d = {a=1, b=2}
for k, v in d do
    print(k, v)
end
