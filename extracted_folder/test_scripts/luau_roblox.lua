-- Simulate Roblox-style globals so we can test patterns the user
-- runs in real scripts. We seed _G with a fake `game` DataModel.
local fake_game = {}
local services = {}
function fake_game:GetService(name)
    if not services[name] then
        services[name] = setmetatable({ __name = name }, {
            __index = function(t, k)
                return function(self, ...) return "called:" .. k end
            end,
        })
    end
    return services[name]
end
function fake_game:HttpGet(url) return "http:" .. url end
function fake_game:IsA(cls) return cls == "DataModel" end
_G.game = fake_game

-- Pattern 1: simple game:GetService
local Players = game:GetService("Players")
print("p1:", Players.__name)

-- Pattern 2: chained method call
local rs = game:GetService("RunService")
print("p2:", rs:FireServer())

-- Pattern 3: game:HttpGet (very common in executors)
print("p3:", game:HttpGet("https://example.com"))

-- Pattern 4: method call with multi-return arg (vararg spread)
local function makeArgs() return "a", "b", "c" end
local ok = Players:Method(makeArgs())
print("p4:", ok)

-- Pattern 5: in a table literal
local tbl = { game:GetService("Workspace"), game:HttpGet("/x") }
print("p5:", tbl[1].__name, tbl[2])

-- Pattern 6: as last arg in a regular call
print("p6:", "got", game:GetService("Lighting").__name)

-- Pattern 7: from inside a function returning the call
local function getSvc() return game:GetService("Stats") end
print("p7:", getSvc().__name)

print("ROBLOX DONE")
