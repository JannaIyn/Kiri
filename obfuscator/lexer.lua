
local M = {}

local KEYWORDS = {
    ["and"]=true, ["break"]=true, ["do"]=true, ["else"]=true, ["elseif"]=true,
    ["end"]=true, ["false"]=true, ["for"]=true, ["function"]=true, ["if"]=true,
    ["in"]=true, ["local"]=true, ["nil"]=true, ["not"]=true, ["or"]=true,
    ["repeat"]=true, ["return"]=true, ["then"]=true, ["true"]=true,
    ["until"]=true, ["while"]=true,
}

local function is_digit(c) return c and c >= '0' and c <= '9' end
local function is_hex(c) return c and ((c >= '0' and c <= '9') or (c >= 'a' and c <= 'f') or (c >= 'A' and c <= 'F')) end
local function is_alpha(c) return c and ((c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or c == '_') end
local function is_alnum(c) return c and (is_alpha(c) or is_digit(c)) end

function M.tokenize(src)
    local tokens = {}
    local i = 1
    local line = 1
    local n = #src

    local function peek(off) return src:sub(i + (off or 0), i + (off or 0)) end
    local function err(msg) error("lex error line " .. line .. ": " .. msg) end

    local function read_long_bracket(level)
        local buf = {}
        if peek() == '\n' then i = i + 1; line = line + 1 end
        while i <= n do
            local c = peek()
            if c == ']' then
                local ok = true
                for k = 1, level do
                    if src:sub(i + k, i + k) ~= '=' then ok = false; break end
                end
                if ok and src:sub(i + level + 1, i + level + 1) == ']' then
                    i = i + level + 2
                    return table.concat(buf)
                end
                buf[#buf+1] = c
                i = i + 1
            else
                if c == '\n' then line = line + 1 end
                buf[#buf+1] = c
                i = i + 1
            end
        end
        err("unterminated long bracket")
    end

    local function try_long_open()
        if peek() ~= '[' then return nil end
        local j = i + 1
        local level = 0
        while src:sub(j, j) == '=' do level = level + 1; j = j + 1 end
        if src:sub(j, j) == '[' then
            i = j + 1
            return level
        end
        return nil
    end

    local function read_string(quote)
        i = i + 1  -- past opening quote
        local buf = {}
        while i <= n do
            local c = peek()
            if c == quote then
                i = i + 1
                return table.concat(buf)
            elseif c == '\\' then
                local nc = peek(1)
                i = i + 2
                if nc == 'n' then buf[#buf+1] = '\n'
                elseif nc == 't' then buf[#buf+1] = '\t'
                elseif nc == 'r' then buf[#buf+1] = '\r'
                elseif nc == '\\' then buf[#buf+1] = '\\'
                elseif nc == "'" then buf[#buf+1] = "'"
                elseif nc == '"' then buf[#buf+1] = '"'
                elseif nc == '0' or nc == '1' or nc == '2' or nc == '3' or
                       nc == '4' or nc == '5' or nc == '6' or nc == '7' or
                       nc == '8' or nc == '9' then
                    i = i - 1
                    local digits = nc
                    if is_digit(peek()) then
                        local d2 = peek()
                        digits = digits .. d2; i = i + 1
                        if is_digit(peek()) then
                            digits = digits .. peek(); i = i + 1
                        end
                    end
                    buf[#buf+1] = string.char(tonumber(digits))
                elseif nc == 'x' then
                    local h1 = peek(); i = i + 1
                    local h2 = peek(); i = i + 1
                    buf[#buf+1] = string.char(tonumber(h1 .. h2, 16))
                elseif nc == 'u' then
                    if peek() ~= '{' then err("malformed \\u escape: missing '{'") end
                    i = i + 1
                    local hstart = i
                    while is_hex(peek()) do i = i + 1 end
                    if peek() ~= '}' then err("malformed \\u escape: missing '}'") end
                    local hex = src:sub(hstart, i - 1)
                    if #hex == 0 then err("empty \\u{} escape") end
                    i = i + 1  -- past '}'
                    local cp = tonumber(hex, 16)
                    if not cp or cp < 0 or cp > 0x10FFFF then
                        err("invalid Unicode codepoint in \\u{} escape")
                    end
                    if cp < 0x80 then
                        buf[#buf+1] = string.char(cp)
                    elseif cp < 0x800 then
                        buf[#buf+1] = string.char(
                            0xC0 + math.floor(cp / 0x40),
                            0x80 + (cp % 0x40))
                    elseif cp < 0x10000 then
                        buf[#buf+1] = string.char(
                            0xE0 + math.floor(cp / 0x1000),
                            0x80 + (math.floor(cp / 0x40) % 0x40),
                            0x80 + (cp % 0x40))
                    else
                        buf[#buf+1] = string.char(
                            0xF0 + math.floor(cp / 0x40000),
                            0x80 + (math.floor(cp / 0x1000) % 0x40),
                            0x80 + (math.floor(cp / 0x40) % 0x40),
                            0x80 + (cp % 0x40))
                    end
                elseif nc == 'z' then
                    while i <= n do
                        local zc = peek()
                        if zc == ' ' or zc == '\t' or zc == '\r' then i = i + 1
                        elseif zc == '\n' then i = i + 1; line = line + 1
                        else break end
                    end
                elseif nc == 'a' then buf[#buf+1] = '\a'
                elseif nc == 'b' then buf[#buf+1] = '\b'
                elseif nc == 'f' then buf[#buf+1] = '\f'
                elseif nc == 'v' then buf[#buf+1] = '\v'
                elseif nc == '\n' then buf[#buf+1] = '\n'; line = line + 1
                else buf[#buf+1] = nc end
            elseif c == '\n' then
                err("unterminated string")
            else
                buf[#buf+1] = c
                i = i + 1
            end
        end
        err("unterminated string")
    end

    local function read_number()
        local start = i
        if peek() == '0' and (peek(1) == 'b' or peek(1) == 'B') then
            i = i + 2
            local bstart = i
            while peek() == '0' or peek() == '1' or peek() == '_' do i = i + 1 end
            local digits = src:sub(bstart, i - 1):gsub('_', '')
            return tonumber(digits, 2)
        end
        if peek() == '0' and (peek(1) == 'x' or peek(1) == 'X') then
            i = i + 2
            while is_hex(peek()) or peek() == '_' do i = i + 1 end
            local lit = src:sub(start, i - 1):gsub('_', '')
            return tonumber(lit)
        end
        while is_digit(peek()) or peek() == '_' do i = i + 1 end
        if peek() == '.' then
            i = i + 1
            while is_digit(peek()) or peek() == '_' do i = i + 1 end
        end
        if peek() == 'e' or peek() == 'E' then
            i = i + 1
            if peek() == '+' or peek() == '-' then i = i + 1 end
            while is_digit(peek()) or peek() == '_' do i = i + 1 end
        end
        local lit = src:sub(start, i - 1):gsub('_', '')
        return tonumber(lit)
    end

    while i <= n do
        local c = peek()

        if c == ' ' or c == '\t' or c == '\r' then
            i = i + 1
        elseif c == '\n' then
            i = i + 1; line = line + 1
        elseif c == '-' and peek(1) == '-' then
            i = i + 2
            if peek() == '[' then
                local saved_i = i
                local saved_line = line
                local level = try_long_open()
                if level then
                    read_long_bracket(level)
                else
                    i = saved_i; line = saved_line
                    while i <= n and peek() ~= '\n' do i = i + 1 end
                end
            else
                while i <= n and peek() ~= '\n' do i = i + 1 end
            end
        elseif c == '[' and (peek(1) == '[' or peek(1) == '=') then
            local lstart = line
            local level = try_long_open()
            if level then
                local s = read_long_bracket(level)
                tokens[#tokens+1] = {type='str', value=s, line=lstart}
            else
                tokens[#tokens+1] = {type='op', value='[', line=line}
                i = i + 1
            end
        elseif c == "'" or c == '"' then
            local lstart = line
            local s = read_string(c)
            tokens[#tokens+1] = {type='str', value=s, line=lstart}
        elseif c == '`' then
            local lstart = line
            i = i + 1
            tokens[#tokens+1] = {type='op', value='(',  line=lstart}
            local buf = {}
            local emitted_first = false
            local function flush_text()
                if not emitted_first then
                    tokens[#tokens+1] = {type='str', value=table.concat(buf), line=line}
                    emitted_first = true
                else
                    tokens[#tokens+1] = {type='op',  value='..', line=line}
                    tokens[#tokens+1] = {type='str', value=table.concat(buf), line=line}
                end
                buf = {}
            end
            local closed = false
            while i <= n do
                local cc = peek()
                if cc == '`' then
                    flush_text()
                    tokens[#tokens+1] = {type='op', value=')', line=line}
                    i = i + 1
                    closed = true
                    break
                elseif cc == '\\' then
                    local nc = peek(1)
                    if nc == '`' then buf[#buf+1] = '`'; i = i + 2
                    elseif nc == '{' then buf[#buf+1] = '{'; i = i + 2
                    elseif nc == '}' then buf[#buf+1] = '}'; i = i + 2
                    elseif nc == '\\' then buf[#buf+1] = '\\'; i = i + 2
                    elseif nc == 'n' then buf[#buf+1] = '\n'; i = i + 2
                    elseif nc == 't' then buf[#buf+1] = '\t'; i = i + 2
                    elseif nc == 'r' then buf[#buf+1] = '\r'; i = i + 2
                    elseif nc == "'" then buf[#buf+1] = "'"; i = i + 2
                    elseif nc == '"' then buf[#buf+1] = '"'; i = i + 2
                    else buf[#buf+1] = nc or ''; i = i + 2 end
                elseif cc == '{' then
                    flush_text()
                    tokens[#tokens+1] = {type='op',   value='..',       line=line}
                    tokens[#tokens+1] = {type='name', value='tostring', line=line}
                    tokens[#tokens+1] = {type='op',   value='(',        line=line}
                    i = i + 1   -- past '{'
                    local depth = 1
                    local expr_start = i
                    while i <= n and depth > 0 do
                        local ec = peek()
                        if ec == '{' then depth = depth + 1; i = i + 1
                        elseif ec == '}' then
                            depth = depth - 1
                            if depth == 0 then break end
                            i = i + 1
                        elseif ec == '"' or ec == "'" then
                            local q = ec; i = i + 1
                            while i <= n do
                                local sc = peek()
                                if sc == '\\' then i = i + 2
                                elseif sc == q then i = i + 1; break
                                elseif sc == '\n' then err("unterminated string in interpolation")
                                else i = i + 1 end
                            end
                        elseif ec == '\n' then
                            err("unterminated brace in backtick string")
                        else
                            i = i + 1
                        end
                    end
                    if depth ~= 0 then err("unterminated '{' in backtick string") end
                    local expr_src = src:sub(expr_start, i - 1)
                    i = i + 1   -- past '}'
                    if expr_src:match('^%s*$') then
                        err("empty interpolation '{}' in backtick string")
                    end
                    local sub_tokens = M.tokenize(expr_src)
                    for ti = 1, #sub_tokens - 1 do  -- drop trailing 'eof'
                        tokens[#tokens+1] = sub_tokens[ti]
                    end
                    tokens[#tokens+1] = {type='op', value=')', line=line}
                elseif cc == '\n' then
                    err("unterminated backtick string")
                else
                    buf[#buf+1] = cc
                    i = i + 1
                end
            end
            if not closed then err("unterminated backtick string") end
        elseif is_digit(c) or (c == '.' and is_digit(peek(1))) then
            local lstart = line
            local v = read_number()
            tokens[#tokens+1] = {type='num', value=v, line=lstart}
        elseif is_alpha(c) then
            local start = i
            while is_alnum(peek()) do i = i + 1 end
            local word = src:sub(start, i - 1)
            if KEYWORDS[word] then
                tokens[#tokens+1] = {type='kw', value=word, line=line}
            else
                tokens[#tokens+1] = {type='name', value=word, line=line}
            end
        elseif c == '.' and peek(1) == '.' and peek(2) == '=' then
            tokens[#tokens+1] = {type='op', value='..=', line=line}; i = i + 3
        elseif c == '.' and peek(1) == '.' and peek(2) == '.' then
            tokens[#tokens+1] = {type='op', value='...', line=line}; i = i + 3
        elseif c == '.' and peek(1) == '.' then
            tokens[#tokens+1] = {type='op', value='..', line=line}; i = i + 2
        elseif c == '=' and peek(1) == '=' then
            tokens[#tokens+1] = {type='op', value='==', line=line}; i = i + 2
        elseif c == '~' and peek(1) == '=' then
            tokens[#tokens+1] = {type='op', value='~=', line=line}; i = i + 2
        elseif c == '<' and peek(1) == '=' then
            tokens[#tokens+1] = {type='op', value='<=', line=line}; i = i + 2
        elseif c == '>' and peek(1) == '=' then
            tokens[#tokens+1] = {type='op', value='>=', line=line}; i = i + 2
        elseif c == ':' and peek(1) == ':' then
            tokens[#tokens+1] = {type='op', value='::', line=line}; i = i + 2
        elseif (c == '+' or c == '-' or c == '*' or c == '/' or c == '%' or c == '^')
               and peek(1) == '=' then
            tokens[#tokens+1] = {type='op', value=c .. '=', line=line}; i = i + 2
        elseif c == '-' and peek(1) == '>' then
            tokens[#tokens+1] = {type='op', value='->', line=line}; i = i + 2
        elseif c == '/' and peek(1) == '/' and peek(2) == '=' then
            tokens[#tokens+1] = {type='op', value='//=', line=line}; i = i + 3
        elseif c == '/' and peek(1) == '/' then
            tokens[#tokens+1] = {type='op', value='//', line=line}; i = i + 2
        elseif c == '+' or c == '-' or c == '*' or c == '/' or c == '%' or
               c == '^' or c == '#' or c == '<' or c == '>' or c == '=' or
               c == '(' or c == ')' or c == '{' or c == '}' or c == '[' or
               c == ']' or c == ';' or c == ':' or c == ',' or c == '.' or
               c == '?' or c == '|' or c == '&' then
            tokens[#tokens+1] = {type='op', value=c, line=line}; i = i + 1
        elseif c == '@' then
            i = i + 1  -- skip '@'
            while is_alnum(peek()) do i = i + 1 end
            if peek() == '(' then
                local depth = 1
                i = i + 1  -- skip '('
                while i <= n and depth > 0 do
                    local ac = peek()
                    if ac == '(' then depth = depth + 1
                    elseif ac == ')' then depth = depth - 1
                    elseif ac == '\n' then line = line + 1
                    end
                    i = i + 1
                end
            end
        else
            err("unexpected character '" .. c .. "'")
        end
    end

    tokens[#tokens+1] = {type='eof', value=nil, line=line}
    return tokens
end

return M
