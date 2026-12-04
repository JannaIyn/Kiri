
local M = {}

function M.rnd_id()
    local hi = math.random(0, 0xFFFF)
    local lo = math.random(0, 0xFFFF)
    return string.format("_%04x%04x", hi, lo)
end

function M.N(v)          return {type='num',    value=v}                         end
function M.S(v)          return {type='str',    value=v}                         end
function M.ID(n)         return {type='name',   value=n}                         end
function M.FLS()         return {type='false'}                                   end
function M.TRU()         return {type='true'}                                    end
function M.BINOP(op,a,b) return {type='binop',  op=op, a=a, b=b}                end
function M.UNOP(op,a)    return {type='unop',   op=op, a=a}                     end
function M.ASSIGN(t,e)   return {type='assign', targets=t, exprs=e}             end
function M.LOCAL(n,e)    return {type='local',  names=n,   exprs=e}             end
function M.BLOCK(s)      return {type='block',  stmts=s}                        end
function M.DO(b)         return {type='do',     body=b}                         end
function M.WHILE(c,b)   return {type='while',  cond=c,   body=b}               end
function M.BREAK()       return {type='break'}                                   end
function M.IF(c,bl,el)   return {type='if', conds=c, blocks=bl, else_block=el}  end

return M
