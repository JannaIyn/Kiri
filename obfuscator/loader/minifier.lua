
local M = {}

function M.minify(src)
    local out = {}
    local i, n = 1, #src
    local function id(c) return c and c:match('[%w_]') ~= nil end
    while i <= n do
        local c  = src:sub(i, i)
        local c2 = src:sub(i, i + 1)
        if c == '"' or c == "'" then
            local q = c
            local j = i + 1
            while j <= n do
                local cc = src:sub(j, j)
                if cc == '\\' then j = j + 2
                elseif cc == q then j = j + 1; break
                else j = j + 1 end
            end
            out[#out+1] = src:sub(i, j - 1)
            i = j
        elseif c == '[' then
            local eq = src:match('^%[(=*)%[', i)
            if eq then
                local close = ']' .. eq .. ']'
                local cend  = src:find(close, i + #eq + 2, true)
                if cend then
                    out[#out+1] = src:sub(i, cend + #close - 1)
                    i = cend + #close
                else
                    out[#out+1] = c; i = i + 1
                end
            else
                out[#out+1] = c; i = i + 1
            end
        elseif c2 == '--' then
            local longeq = src:match('^%-%-%[(=*)%[', i)
            if longeq then
                local close = ']' .. longeq .. ']'
                local cend  = src:find(close, i + 4 + #longeq, true)
                i = cend and (cend + #close) or (n + 1)
            else
                local nl = src:find('\n', i + 2, true) or (n + 1)
                i = nl
            end
        elseif c == ' ' or c == '\t' or c == '\n' or c == '\r' then
            local j = i
            while j <= n do
                local cc = src:sub(j, j)
                if cc == ' ' or cc == '\t' or cc == '\n' or cc == '\r' then
                    j = j + 1
                else break end
            end
            local prev   = out[#out] and out[#out]:sub(-1, -1)
            local next_c = src:sub(j, j)
            if id(prev) and id(next_c) then out[#out+1] = ' ' end
            i = j
        else
            out[#out+1] = c
            i = i + 1
        end
    end
    return table.concat(out)
end

return M
