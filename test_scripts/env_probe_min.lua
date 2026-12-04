-- Minimal probe. Only uses constructs the logger already proved it supports.
-- Run this directly in the logger (do NOT obfuscate it).

local lines = {}
local function L(x) lines[#lines+1]=tostring(x) end

-- A: chunk name (the key fingerprint)
if debug and debug.getinfo then
    local ok,i=pcall(debug.getinfo,1,"Sl")
    if ok and i then
        L("SRC="..tostring(i.source))
        L("LD="..tostring(i.linedefined))
        L("CL="..tostring(i.currentline))
    end
end

-- B: pcall integrity
local ok1,w=pcall(function() return debug.getinfo(pcall,"S").what end)
L("PCALL_W="..tostring(w))

-- C: globals
local g=_G or _ENV or (getfenv and getfenv(0)) or nil
L("G_PCALL="..tostring(g and g.pcall==pcall))

-- D: game basics
local ok2,r2=pcall(function() return game:IsA("DataModel") end)
L("GAME_ISA="..tostring(ok2).."|"..tostring(r2))

local ok3,r3=pcall(function() return game.ClassName end)
L("GAME_CN="..tostring(ok3).."|"..tostring(r3))

if getrawmetatable then
    local ok4,mt=pcall(getrawmetatable,game)
    L("RAWMT="..tostring(ok4).."|"..type(mt))
    if ok4 and type(mt)=="table" then
        L("NAMECALL="..tostring(rawget(mt,"__namecall")~=nil))
    end
end

-- E: RunService connection
local ok5,rs=pcall(game.GetService,game,"RunService")
L("RS="..tostring(ok5).."|"..type(rs))
if ok5 and rs then
    local ok6,hb=pcall(function() return rs.Heartbeat end)
    L("HB="..tostring(ok6).."|"..type(hb))
    if ok6 and hb then
        local ok7,conn=pcall(function() return hb:Connect(function()end) end)
        L("CONN="..tostring(ok7).."|"..type(conn))
        if ok7 and conn then
            L("DISC="..tostring(conn.Disconnect~=nil))
            L("DISC_T="..type(conn.Disconnect))
            pcall(function() conn:Disconnect() end)
        end
    end
end

-- F: Enum integrity
local ok8,e1=pcall(function() return Enum.ZIndexBehavior.Sibling end)
L("ENUM_ZIB="..tostring(ok8).."|"..tostring(e1))

local ok9,e2=pcall(function() return Enum.SizeConstraint.RelativeXY end)
L("ENUM_SC="..tostring(ok9).."|"..tostring(e2))

-- G: writefile availability
L("WF="..tostring(writefile~=nil))

-- Output
local out=table.concat(lines,"\n")
pcall(print,out)
pcall(warn,out)
if writefile then pcall(writefile,"probe.txt",out) end
