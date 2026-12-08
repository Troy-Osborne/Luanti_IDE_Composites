-- Pure Lua prototype: declarative interface validation, no Luanti dependency.
-- Not loaded by S01. No executable callbacks are accepted from a descriptor.
local M = {}
local function id(x)
    return type(x)=="string" and #x<=64 and x:match("^[%w_][%w_.%-]*$")~=nil
end
local function text(x,limit)
    return type(x)=="string" and #x>0 and #x<=limit and not x:find("%c")
end
local function integer(x)
    return type(x)=="number" and x==x and math.abs(x)<=1000000000 and x%1==0
end
local function keys(x,allowed)
    if type(x)~="table" or getmetatable(x)~=nil then return false end
    for k in pairs(x) do if not allowed[k] then return false end end
    return true
end
local function array(x,limit)
    if type(x)~="table" or getmetatable(x)~=nil or #x>limit then return false end
    local count=0
    for k in pairs(x) do
        if not integer(k) or k<1 or k>#x then return false end
        count=count+1
    end
    return count==#x
end
local top={version=true,id=true,title=true,help=true,controls=true}
local common={id=true,kind=true,label=true,help=true,resource=true,min=true,max=true,capability=true}
function M.validate(d)
    if not keys(d,top) or d.version~=1 or not id(d.id) or not text(d.title,120)
        or not text(d.help,1000) or not array(d.controls,32) then return nil,"invalid_descriptor" end
    local clean={version=1,id=d.id,title=d.title,help=d.help,controls={}}
    local seen={}
    for _,c in ipairs(d.controls) do
        if not keys(c,common) or not id(c.id) or seen[c.id] or not text(c.label,120)
            or not text(c.help,1000) then return nil,"invalid_control" end
        local out={id=c.id,kind=c.kind,label=c.label,help=c.help}
        if c.kind=="readout" then
            if not id(c.resource) or c.min~=nil or c.max~=nil or c.capability~=nil then
                return nil,"invalid_readout" end
            out.resource=c.resource
        elseif c.kind=="integer" then
            if not id(c.resource) or not integer(c.min) or not integer(c.max) or c.min>c.max
                or c.capability~=nil then return nil,"invalid_integer_control" end
            out.resource,out.min,out.max=c.resource,c.min,c.max
        elseif c.kind=="action" then
            if not id(c.capability) or c.resource~=nil or c.min~=nil or c.max~=nil then
                return nil,"invalid_action" end
            out.capability=c.capability
        else return nil,"unknown_control_kind" end
        seen[c.id]=true
        clean.controls[#clean.controls+1]=out
    end
    return clean
end
-- Translate one interaction into a request; never execute it here. The caller
-- must check actual player permissions, resource ownership and current revision.
function M.request(descriptor,control_id,raw,expected_revision,current_revision)
    local d,err=M.validate(descriptor)
    if not d then return nil,err end
    if not integer(expected_revision) or expected_revision<0 or expected_revision~=current_revision then
        return nil,"stale_revision" end
    for _,c in ipairs(d.controls) do
        if c.id==control_id then
            if c.kind=="readout" then return nil,"read_only" end
            if c.kind=="action" then
                if raw~=nil then return nil,"unexpected_argument" end
                return {kind="invoke",capability=c.capability,expected_revision=expected_revision}
            end
            local n=type(raw)=="string" and #raw<=12 and raw:match("^%-?%d+$") and tonumber(raw) or nil
            if not integer(n) or n<c.min or n>c.max then return nil,"invalid_value" end
            return {kind="write",resource=c.resource,value=n,expected_revision=expected_revision}
        end
    end
    return nil,"unknown_control"
end
return M
