-- Environment probe for logger sandbox analysis.
-- Uses multiple output channels in case print/warn are suppressed.
-- Each test is wrapped in pcall so one failure doesn't stop the rest.

local out_lines = {}
local function log(line)
    out_lines[#out_lines + 1] = tostring(line)
end
local function flush()
    local txt = table.concat(out_lines, "\n")
    -- Try every output channel; at least one should work.
    pcall(print, txt)
    pcall(warn, txt)
    pcall(error, txt, 0)   -- non-fatal because of pcall
    -- Roblox-specific fallbacks
    pcall(function()
        local sg = Instance.new("ScreenGui")
        sg.Parent = game:GetService("Players").LocalPlayer and game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui") or game:GetService("CoreGui")
        local tl = Instance.new("TextLabel")
        tl.Size = UDim2.new(1, 0, 1, 0)
        tl.Text = txt
        tl.TextWrapped = true
        tl.TextColor3 = Color3.new(1, 1, 1)
        tl.BackgroundColor3 = Color3.new(0, 0, 0)
        tl.Parent = sg
    end)
    -- Alternative: write to workspace
    pcall(function()
        if writefile then writefile("probe_result.txt", txt) end
    end)
end

local function section(name)
    log("=== " .. name .. " ===")
end

section("A. SCRIPT IDENTITY")
pcall(function()
    if debug and debug.getinfo then
        local ok, info = pcall(debug.getinfo, 1, "Sl")
        if ok and info then
            log("source=" .. tostring(info.source))
            log("linedefined=" .. tostring(info.linedefined))
            log("currentline=" .. tostring(info.currentline))
        else
            log("getinfo FAILED: " .. tostring(info))
        end
    else
        log("debug.getinfo=nil")
    end
end)

pcall(function()
    if debug and debug.info then
        local ok, s = pcall(debug.info, 1, "S")
        if ok then log("info_S=" .. tostring(s)) end
        local ok2, l = pcall(debug.info, 1, "l")
        if ok2 then log("info_l=" .. tostring(l)) end
    end
end)

section("B. PCALL INTEGRITY")
pcall(function()
    local ok, what = pcall(function() return debug.getinfo(pcall, "S").what end)
    log("pcall.what=" .. tostring(what) .. " ok=" .. tostring(ok))
end)

pcall(function()
    local ok, msg = pcall(error, "sentinel_12345", 0)
    log("error_rt=" .. tostring(ok == false and tostring(msg):find("sentinel_12345") ~= nil))
end)

pcall(function()
    local ok, dumped = pcall(string.dump, pcall)
    log("dump_pcall=" .. tostring(ok) .. " type=" .. type(dumped))
    if ok then
        local ok2, info = pcall(debug.getinfo, string.dump, "S")
        if ok2 and info then log("dump.what=" .. tostring(info.what)) end
    end
end)

section("C. GLOBALS")
pcall(function()
    local g = _G or _ENV or (getfenv and getfenv(0)) or nil
    log("_G=" .. tostring(g ~= nil) .. " type=" .. type(g))
    if g then
        log("_G.pcall=" .. tostring(rawget(g, "pcall") ~= nil))
        log("_G.pcall==local=" .. tostring(g.pcall == pcall))
        log("_G.print=" .. tostring(rawget(g, "print") ~= nil))
        log("_G.warn=" .. tostring(rawget(g, "warn") ~= nil))
    end
end)

section("D. GAME")
pcall(function()
    local ok, r = pcall(function() return game:IsA("DataModel") end)
    log("game_IsA=" .. tostring(ok) .. " r=" .. tostring(r))
end)

pcall(function()
    local ok, r = pcall(function() return game.ClassName end)
    log("game_ClassName=" .. tostring(ok) .. " r=" .. tostring(r))
end)

pcall(function()
    local ok, r = pcall(function() return type(game.GetChildren) end)
    log("game_GetChildren=" .. tostring(ok) .. " t=" .. tostring(r))
end)

pcall(function()
    if getrawmetatable then
        local ok, mt = pcall(getrawmetatable, game)
        log("rawmt=" .. tostring(ok) .. " mt=" .. tostring(mt) .. " type=" .. type(mt))
        if ok and type(mt) == "table" then
            log("rawmt.__namecall=" .. tostring(rawget(mt, "__namecall") ~= nil))
            for k, v in pairs(mt) do
                log("rawmt[" .. tostring(k) .. "]=" .. type(v))
            end
        end
    else
        log("getrawmetatable=nil")
    end
end)

section("E. SERVICES")
pcall(function()
    local ok, rs = pcall(game.GetService, game, "RunService")
    log("RunService=" .. tostring(ok) .. " type=" .. type(rs))
    if ok and rs then
        log("RS_ClassName=" .. tostring(rs.ClassName))
        local ok2, hb = pcall(function() return rs.Heartbeat end)
        log("Heartbeat=" .. tostring(ok2) .. " type=" .. type(hb))
        if ok2 and hb then
            local ok3, conn = pcall(function() return hb:Connect(function() end) end)
            log("Connect=" .. tostring(ok3) .. " type=" .. type(conn))
            if ok3 and conn then
                local tn = typeof and typeof(conn) or type(conn)
                log("conn_typeof=" .. tostring(tn))
                log("conn_Disconnect=" .. tostring(conn.Disconnect ~= nil))
                log("conn_Disconnect_type=" .. type(conn.Disconnect))
                pcall(function() conn:Disconnect() end)
            end
        end
    end
end)

pcall(function()
    local ok = pcall(game.GetService, game, "ContextActionService")
    log("CAS=" .. tostring(ok))
end)

pcall(function()
    local ok = pcall(game.GetService, game, "UserInputService")
    log("UIS=" .. tostring(ok))
end)

section("F. INSTANCES")
pcall(function()
    local ok, inst = pcall(Instance.new, "ScreenGui")
    log("new_ScreenGui=" .. tostring(ok) .. " type=" .. type(inst))
    if ok and inst then
        log("inst_ClassName=" .. tostring(inst.ClassName))
        log("inst_IsA=" .. tostring(inst:IsA("ScreenGui")))
    end
end)

pcall(function()
    local ok, inst = pcall(Instance.new, "ImageButton")
    log("new_ImageButton=" .. tostring(ok) .. " type=" .. type(inst))
    if ok and inst then
        local ok2 = pcall(function() inst.Size = UDim2.new(0, 0, 0, 0) end)
        log("Size_set=" .. tostring(ok2))
        local ok3, sc = pcall(function() return inst.SizeConstraint end)
        log("SizeConstraint_get=" .. tostring(ok3) .. " r=" .. tostring(sc))
    end
end)

section("G. VALUE TYPES")
pcall(function()
    local ok, r = pcall(function() return Enum.ZIndexBehavior.Sibling end)
    log("Enum_ZIB=" .. tostring(ok) .. " r=" .. tostring(r))
end)

pcall(function()
    local ok, r = pcall(function() return Enum.SizeConstraint.RelativeXY end)
    log("Enum_SC=" .. tostring(ok) .. " r=" .. tostring(r))
end)

pcall(function()
    local ok = pcall(Color3.fromRGB, 255, 255, 255)
    log("Color3=" .. tostring(ok))
end)

pcall(function()
    local ok = pcall(function() return UDim2.new(0.5, 0, 0.5, 0) end)
    log("UDim2=" .. tostring(ok))
end)

section("H. STDLIB HOOK TARGETS")
log("string_byte=" .. tostring(string.byte ~= nil))
log("string_sub=" .. tostring(string.sub ~= nil))
log("string_char=" .. tostring(string.char ~= nil))
log("table_concat=" .. tostring(table.concat ~= nil))
log("tonumber=" .. tostring(tonumber ~= nil))
log("math_random=" .. tostring(math.random ~= nil))

section("I. DEBUG")
pcall(function()
    if debug and debug.gethook then
        local ok, hk = pcall(debug.gethook)
        log("gethook=" .. tostring(ok) .. " r=" .. tostring(hk))
    else
        log("gethook=nil")
    end
end)

pcall(function()
    if debug and debug.getinfo then
        local ok, info = pcall(debug.getinfo, 1, "n")
        log("getinfo_name=" .. tostring(ok) .. " r=" .. tostring(info and info.name))
    end
end)

section("J. WRITEFILE / READFILE")
log("writefile=" .. tostring(writefile ~= nil))
log("readfile=" .. tostring(readfile ~= nil))
log("isfile=" .. tostring(isfile ~= nil))

section("DONE")
flush()
