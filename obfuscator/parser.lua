
local M = {}

function M.parse(tokens)
    local pos = 1

    local function peek(off) return tokens[pos + (off or 0)] end
    local function advance() local t = tokens[pos]; pos = pos + 1; return t end
    local function err(msg)
        local t = tokens[pos]
        error("parse error line " .. (t and t.line or '?') .. ": " .. msg ..
              " (got " .. (t and t.type or 'eof') .. " '" .. tostring(t and t.value) .. "')")
    end
    local function check(typ, val)
        local t = tokens[pos]
        if t.type ~= typ then return false end
        if val ~= nil and t.value ~= val then return false end
        return true
    end
    local function accept(typ, val)
        if check(typ, val) then return advance() end
        return nil
    end
    local function expect(typ, val)
        if not check(typ, val) then err("expected " .. typ .. " '" .. tostring(val) .. "'") end
        return advance()
    end

    local parse_expr, parse_block, parse_stmt, parse_prefix_expr, parse_simple_expr

    local BINOP_PRIO = {
        ['or']  = {1, 1},
        ['and'] = {2, 2},
        ['<']   = {3, 3}, ['>']  = {3, 3}, ['<='] = {3, 3}, ['>='] = {3, 3},
        ['~=']  = {3, 3}, ['=='] = {3, 3},
        ['..']  = {5, 4},   -- right-assoc
        ['+']   = {6, 6}, ['-']  = {6, 6},
        ['*']   = {7, 7}, ['/']  = {7, 7}, ['%']  = {7, 7}, ['//'] = {7, 7},
        ['^']   = {10, 9},  -- right-assoc
    }
    local UNARY_PRIO = 8

    local function is_binop(t)
        if t.type == 'op' or t.type == 'kw' then
            return BINOP_PRIO[t.value]
        end
    end

    local COMPOUND_OP = {
        ['+=']='+', ['-=']='-', ['*=']='*', ['/=']='/',
        ['%=']='%', ['^=']='^', ['..=']='..', ['//=']='//',
    }

    local function skip_balanced(open, close)
        expect('op', open)
        local d = 1
        while d > 0 do
            local t = tokens[pos]
            if t.type == 'eof' then err("unterminated type group '" .. open .. "'") end
            if t.type == 'op' then
                if t.value == open then d = d + 1
                elseif t.value == close then d = d - 1 end
            end
            advance()
        end
    end

    local try_skip_generic_params, try_skip_type

    local function skip_type_primitive()
        local t = tokens[pos]
        if t.type == 'op' and t.value == '<' then
            try_skip_generic_params()
            skip_balanced('(', ')')
            return
        end
        if t.type == 'op' and t.value == '(' then skip_balanced('(', ')'); return end
        if t.type == 'op' and t.value == '{' then skip_balanced('{', '}'); return end
        if t.type == 'op' and t.value == '...' then
            advance()
            local nt = tokens[pos]
            if nt and (nt.type == 'name' or (nt.type == 'op' and (nt.value == '(' or nt.value == '{'))) then
                skip_type_primitive()
            end
            return
        end
        if t.type == 'kw' and (t.value == 'nil' or t.value == 'true' or t.value == 'false') then
            advance(); return
        end
        if t.type == 'str' or t.type == 'num' then advance(); return end
        if t.type == 'name' then
            advance()
            while true do
                if check('op', '.') then
                    advance()
                    expect('name')
                elseif check('op', '<') then
                    try_skip_generic_params()
                elseif check('op', '(') then
                    skip_balanced('(', ')')
                elseif check('op', '...') then
                    advance()
                    break
                else
                    break
                end
            end
            return
        end
        err("expected Luau type expression")
    end

    function try_skip_type()
        while check('op', '|') or check('op', '&') do advance() end
        skip_type_primitive()
        while true do
            local t = tokens[pos]
            if t.type ~= 'op' then return end
            local v = t.value
            if v == '?' then
                advance()
            elseif v == '|' or v == '&' then
                advance(); skip_type_primitive()
            elseif v == '->' then
                advance(); try_skip_type(); return
            else
                return
            end
        end
    end

    function try_skip_generic_params()
        if not (peek().type == 'op' and peek().value == '<') then return end
        advance()  -- consume '<'
        local depth = 1
        while depth > 0 do
            local t = tokens[pos]
            if t.type == 'eof' then err("unterminated generic params") end
            if t.type == 'op' then
                if t.value == '<' then depth = depth + 1
                elseif t.value == '>' then depth = depth - 1 end
            end
            advance()
        end
    end

    local function parse_table()
        expect('op', '{')
        local fields = {}
        while not check('op', '}') do
            local field
            if check('op', '[') then
                advance()
                local k = parse_expr()
                expect('op', ']')
                expect('op', '=')
                local v = parse_expr()
                field = {kind='hash', key=k, val=v}
            elseif check('name') and peek(1).type == 'op' and peek(1).value == '=' then
                local n = advance().value
                advance()
                local v = parse_expr()
                field = {kind='hash', key={type='str', value=n}, val=v}
            else
                local v = parse_expr()
                field = {kind='array', val=v}
            end
            fields[#fields+1] = field
            if accept('op', ',') or accept('op', ';') then
            else
                break
            end
        end
        expect('op', '}')
        return {type='table', fields=fields}
    end

    local function parse_func_body(self_param)
        try_skip_generic_params()
        expect('op', '(')
        local params = {}
        local is_vararg = false
        if self_param then
            params[#params+1] = 'self'
        end
        if not check('op', ')') then
            while true do
                if check('op', '...') then
                    advance()
                    is_vararg = true
                    if accept('op', ':') then try_skip_type() end
                    break
                end
                local n = expect('name').value
                params[#params+1] = n
                if accept('op', ':') then try_skip_type() end
                if not accept('op', ',') then break end
            end
        end
        expect('op', ')')
        if accept('op', ':') then try_skip_type() end
        local body = parse_block()
        expect('kw', 'end')
        return {type='func', params=params, is_vararg=is_vararg, body=body}
    end

    local function parse_call_args()
        if accept('op', '(') then
            local args = {}
            if not check('op', ')') then
                args[#args+1] = parse_expr()
                while accept('op', ',') do
                    args[#args+1] = parse_expr()
                end
            end
            expect('op', ')')
            return args
        elseif check('str') then
            return { {type='str', value=advance().value} }
        elseif check('op', '{') then
            return { parse_table() }
        else
            err("expected function arguments")
        end
    end

    function parse_prefix_expr()
        local base
        if accept('op', '(') then
            base = parse_expr()
            expect('op', ')')
            base = {type='paren', inner=base}
        elseif check('name') then
            base = {type='name', value=advance().value}
        else
            err("expected name or '('")
        end
        while true do
            if check('op', '.') then
                advance()
                local n = expect('name').value
                base = {type='index', obj=base, key={type='str', value=n}}
            elseif check('op', '[') then
                advance()
                local k = parse_expr()
                expect('op', ']')
                base = {type='index', obj=base, key=k}
            elseif check('op', ':') then
                advance()
                local m = expect('name').value
                local args = parse_call_args()
                base = {type='mcall', obj=base, method=m, args=args}
            elseif check('op', '(') or check('op', '{') or check('str') then
                local args = parse_call_args()
                base = {type='call', fn=base, args=args}
            else
                break
            end
        end
        return base
    end

    function parse_simple_expr()
        local t = tokens[pos]
        if t.type == 'num' then advance(); return {type='num', value=t.value} end
        if t.type == 'str' then advance(); return {type='str', value=t.value} end
        if t.type == 'kw' then
            if t.value == 'nil' then advance(); return {type='nil'} end
            if t.value == 'true' then advance(); return {type='true'} end
            if t.value == 'false' then advance(); return {type='false'} end
            if t.value == 'function' then advance(); return parse_func_body(false) end
            if t.value == 'if' then
                advance()
                local conds, blocks = {}, {}
                conds[1] = parse_expr()
                expect('kw', 'then')
                blocks[1] = {type='block', stmts={ {type='return', exprs={parse_expr()}} }}
                while accept('kw', 'elseif') do
                    conds[#conds+1] = parse_expr()
                    expect('kw', 'then')
                    blocks[#blocks+1] = {type='block', stmts={ {type='return', exprs={parse_expr()}} }}
                end
                expect('kw', 'else')
                local else_block = {type='block', stmts={ {type='return', exprs={parse_expr()}} }}
                local if_node = {type='if', conds=conds, blocks=blocks, else_block=else_block}
                local fn = {type='func', params={}, is_vararg=false,
                            body={type='block', stmts={if_node}}}
                return {type='call',
                        fn={type='paren', inner=fn},
                        args={}}
            end
        end
        if t.type == 'op' then
            if t.value == '...' then advance(); return {type='vararg'} end
            if t.value == '{' then return parse_table() end
        end
        return parse_prefix_expr()
    end

    local function parse_subexpr(limit)
        local left
        local t = tokens[pos]
        if (t.type == 'op' and (t.value == '-' or t.value == '#')) or
           (t.type == 'kw' and t.value == 'not') then
            local op = advance().value
            local operand = parse_subexpr(UNARY_PRIO)
            left = {type='unop', op=op, a=operand}
        else
            left = parse_simple_expr()
        end
        while check('op', '::') do
            advance()
            try_skip_type()
        end
        while true do
            local tk = tokens[pos]
            local prio = is_binop(tk)
            if not prio or prio[1] <= limit then break end
            local op = advance().value
            local right = parse_subexpr(prio[2])
            if op == '//' then
                left = {type='call',
                        fn={type='index',
                            obj={type='name', value='math'},
                            key={type='str', value='floor'}},
                        args={ {type='binop', op='/', a=left, b=right} }}
            else
                left = {type='binop', op=op, a=left, b=right}
            end
        end
        while check('op', '::') do
            advance()
            try_skip_type()
        end
        return left
    end

    function parse_expr()
        return parse_subexpr(0)
    end

    local function parse_explist()
        local exprs = { parse_expr() }
        while accept('op', ',') do
            exprs[#exprs+1] = parse_expr()
        end
        return exprs
    end

    local function parse_namelist()
        local names = { expect('name').value }
        while accept('op', ',') do
            names[#names+1] = expect('name').value
        end
        return names
    end

    function parse_stmt()
        local t = tokens[pos]

        if t.type == 'name' and t.value == 'type' then
            local nxt = peek(1)
            local nxt2 = peek(2)
            if nxt and nxt.type == 'name' and nxt2 and
               (((nxt2.type == 'op') and (nxt2.value == '=' or nxt2.value == '<'))) then
                advance()                                   -- type
                advance()                                   -- alias name
                try_skip_generic_params()                   -- optional <T,...>
                expect('op', '=')
                try_skip_type()
                return {type='do', body={type='block', stmts={}}}
            end
        end
        if t.type == 'name' and t.value == 'export' then
            local nxt = peek(1)
            if nxt and nxt.type == 'name' and nxt.value == 'type' then
                advance()                                   -- export
                advance()                                   -- type
                expect('name')                              -- alias name
                try_skip_generic_params()
                expect('op', '=')
                try_skip_type()
                return {type='do', body={type='block', stmts={}}}
            end
        end
        if t.type == 'name' and t.value == 'continue' then
            local nxt = peek(1)
            local is_expr_continuation =
                nxt and nxt.type == 'op' and (
                    nxt.value == '(' or nxt.value == '[' or nxt.value == '.' or
                    nxt.value == ':' or nxt.value == ',' or nxt.value == '=' or
                    COMPOUND_OP[nxt.value])
            local is_str_call = nxt and nxt.type == 'str'   -- continue "..."
            local is_table_call = nxt and nxt.type == 'op' and nxt.value == '{'
            if not is_expr_continuation and not is_str_call and not is_table_call then
                advance()
                return {type='continue'}
            end
        end

        if t.type == 'kw' then
            local kw = t.value
            if kw == 'local' then
                advance()
                if accept('kw', 'function') then
                    local name = expect('name').value
                    local body = parse_func_body(false)
                    return {type='funcdecl', is_local=true,
                            target={type='name', value=name}, body=body}
                end
                local names = { expect('name').value }
                if accept('op', ':') then try_skip_type() end
                while accept('op', ',') do
                    names[#names+1] = expect('name').value
                    if accept('op', ':') then try_skip_type() end
                end
                local exprs = {}
                if accept('op', '=') then exprs = parse_explist() end
                return {type='local', names=names, exprs=exprs}
            elseif kw == 'if' then
                advance()
                local conds, blocks = {}, {}
                conds[1] = parse_expr()
                expect('kw', 'then')
                blocks[1] = parse_block()
                while accept('kw', 'elseif') do
                    conds[#conds+1] = parse_expr()
                    expect('kw', 'then')
                    blocks[#blocks+1] = parse_block()
                end
                local else_block
                if accept('kw', 'else') then
                    else_block = parse_block()
                end
                expect('kw', 'end')
                return {type='if', conds=conds, blocks=blocks, else_block=else_block}
            elseif kw == 'while' then
                advance()
                local cond = parse_expr()
                expect('kw', 'do')
                local body = parse_block()
                expect('kw', 'end')
                return {type='while', cond=cond, body=body}
            elseif kw == 'repeat' then
                advance()
                local body = parse_block()
                expect('kw', 'until')
                local cond = parse_expr()
                return {type='repeat', body=body, cond=cond}
            elseif kw == 'for' then
                advance()
                local first = expect('name').value
                if accept('op', '=') then
                    local init = parse_expr()
                    expect('op', ',')
                    local limit = parse_expr()
                    local step
                    if accept('op', ',') then step = parse_expr() end
                    expect('kw', 'do')
                    local body = parse_block()
                    expect('kw', 'end')
                    return {type='fornum', name=first, init=init, limit=limit, step=step, body=body}
                else
                    local names = {first}
                    while accept('op', ',') do
                        names[#names+1] = expect('name').value
                    end
                    expect('kw', 'in')
                    local exprs = parse_explist()
                    expect('kw', 'do')
                    local body = parse_block()
                    expect('kw', 'end')
                    return {type='forgen', names=names, exprs=exprs, body=body}
                end
            elseif kw == 'function' then
                advance()
                local target = {type='name', value=expect('name').value}
                local is_method = false
                while accept('op', '.') do
                    local n = expect('name').value
                    target = {type='index', obj=target, key={type='str', value=n}}
                end
                if accept('op', ':') then
                    local n = expect('name').value
                    target = {type='index', obj=target, key={type='str', value=n}}
                    is_method = true
                end
                local body = parse_func_body(is_method)
                return {type='funcdecl', is_local=false, target=target, body=body}
            elseif kw == 'return' then
                advance()
                local exprs = {}
                if not (check('eof') or check('kw','end') or check('kw','else') or
                        check('kw','elseif') or check('kw','until') or check('op',';')) then
                    exprs = parse_explist()
                end
                accept('op', ';')
                return {type='return', exprs=exprs}
            elseif kw == 'break' then
                advance()
                return {type='break'}
            elseif kw == 'do' then
                advance()
                local body = parse_block()
                expect('kw', 'end')
                return {type='do', body=body}
            end
        end

        local e = parse_prefix_expr()
        if check('op', '=') or check('op', ',') then
            local targets = {e}
            while accept('op', ',') do
                targets[#targets+1] = parse_prefix_expr()
            end
            expect('op', '=')
            local exprs = parse_explist()
            for _, t in ipairs(targets) do
                if t.type ~= 'name' and t.type ~= 'index' then
                    err("invalid assignment target")
                end
            end
            return {type='assign', targets=targets, exprs=exprs}
        end
        do
            local tk = tokens[pos]
            if tk.type == 'op' and COMPOUND_OP[tk.value] then
                if e.type ~= 'name' and e.type ~= 'index' then
                    err("invalid compound-assignment target")
                end
                local cop = COMPOUND_OP[tk.value]
                advance()
                local rhs = parse_expr()
                local new_val
                if cop == '//' then
                    new_val = {type='call',
                               fn={type='index',
                                   obj={type='name', value='math'},
                                   key={type='str', value='floor'}},
                               args={ {type='binop', op='/', a=e, b=rhs} }}
                else
                    new_val = {type='binop', op=cop, a=e, b=rhs}
                end
                return {type='assign', targets={e}, exprs={new_val}}
            end
        end
        if e.type ~= 'call' and e.type ~= 'mcall' then
            err("syntax error: expected statement")
        end
        return {type='call_stmt', expr=e}
    end

    function parse_block()
        local stmts = {}
        while true do
            if check('eof') or check('kw', 'end') or check('kw', 'else') or
               check('kw', 'elseif') or check('kw', 'until') then
                break
            end
            if accept('op', ';') then
            else
                local s = parse_stmt()
                stmts[#stmts+1] = s
                if s.type == 'return' then break end
            end
        end
        return {type='block', stmts=stmts}
    end

    local block = parse_block()
    if not check('eof') then err("unexpected tokens after block") end
    return block
end

return M
