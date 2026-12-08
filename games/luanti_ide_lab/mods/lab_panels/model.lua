-- Inert scalar control schema. No formspec or executable code from providers.
local M={}
local function id(v) return type(v)=="string" and #v<=64 and v:match("^[%a_][%w_]*$")~=nil end
local function text(v,n) return type(v)=="string" and #v<=n and not v:find("%c") end
local function number(v) return type(v)=="number" and v==v and math.abs(v)<=1e100 end
function M.validate(s)
    if type(s)~="table" or s.version~=1 or not text(s.title,80) or s.title=="" then return nil,"invalid_schema" end
    local fields=s.fields
    if fields==nil and s.field_count==0 then fields={} end
    if type(fields)~="table" then return nil,"invalid_fields" end
    if #fields>8 then return nil,"field_limit" end
    local count=0;for k in pairs(fields) do if type(k)~="number" or k%1~=0 or k<1 or k>#fields then return nil,"invalid_fields" end;count=count+1 end
    if count~=#fields then return nil,"invalid_fields" end
    local clean={version=1,title=s.title,field_count=#fields,fields={}}
    local seen={}
    for i,f in ipairs(fields) do
        if type(f)~="table" or not id(f.key) or seen[f.key] or not text(f.label,80) or not text(f.help or "",240) then return nil,"invalid_field" end
        local c={key=f.key,label=f.label,help=f.help or "",kind=f.kind,default=f.default}
        if f.kind=="number" or f.kind=="integer" then
            if not number(f.min) or not number(f.max) or f.min>f.max or not number(f.default) or f.default<f.min or f.default>f.max then return nil,"invalid_range" end
            if f.kind=="integer" and (f.default%1~=0 or f.min%1~=0 or f.max%1~=0) then return nil,"invalid_integer" end
            c.min,c.max=f.min,f.max
        elseif f.kind=="text" then
            if not text(f.default,1024) then return nil,"invalid_text" end
        elseif f.kind=="boolean" then
            if type(f.default)~="boolean" then return nil,"invalid_boolean" end
        else return nil,"unsupported_field" end
        seen[f.key]=true;clean.fields[i]=c
    end
    return clean
end
function M.decode(schema,raw)
    local s,why=M.validate(schema);if not s then return nil,why end
    if type(raw)~="table" then return nil,"invalid_input" end
    local out={}
    for i,f in ipairs(s.fields) do
        local v=raw["arg_"..i]
        if f.kind=="number" or f.kind=="integer" then
            if type(v)~="string" or #v>64 then return nil,"invalid_number:"..f.key end
            v=tonumber(v)
            if not number(v) or v<f.min or v>f.max or (f.kind=="integer" and v%1~=0) then return nil,"invalid_number:"..f.key end
        elseif f.kind=="boolean" then
            if v~="true" and v~="false" then return nil,"invalid_boolean:"..f.key end
            v=v=="true"
        elseif not text(v,1024) then return nil,"invalid_text:"..f.key end
        out[f.key]=v
    end
    return out
end
function M.render(schema,values,esc)
    local out={}
    for i,f in ipairs(schema.fields) do
        local v=values[f.key];if v==nil or (f.kind=="boolean" and type(v)~="boolean") or (f.kind~="boolean" and type(v)~="number" and type(v)~="string") then v=f.default end
        local x=.5+((i-1)%2)*7.2;local y=2+math.floor((i-1)/2)*1.35
        local key="arg_"..i
        if f.kind=="boolean" then
            out[#out+1]="checkbox["..x..","..y..";"..key..";"..esc(f.label)..";"..tostring(v).."]"
        else
            out[#out+1]="field["..x..","..y..";6.9,0.8;"..key..";"..esc(f.label)..";"..esc(tostring(v)).."]"
        end
        out[#out+1]="tooltip["..key..";"..esc(f.help).."]"
    end
    return table.concat(out)
end
function M.selftest()
    local s={version=1,title="Test",fields={{key="n",label="Number",kind="integer",default=2,min=0,max=10},{key="flag",label="Flag",kind="boolean",default=false},{key="msg",label="Text",kind="text",default=""}}}
    local clean=M.validate(s)
    local v=M.decode(s,{arg_1="3",arg_2="false",arg_3="hi",evil="ignored"})
    local r={schema=clean~=nil,typed=v and v.n==3 and v.flag==false and v.msg=="hi" and v.evil==nil,
        range=not M.decode(s,{arg_1="11",arg_2="true",arg_3="hi"}),
        fraction=not M.decode(s,{arg_1="1.5",arg_2="true",arg_3="hi"}),
        missing=not M.decode(s,{arg_1="3",arg_3="hi"}),
        render=M.render(clean,{flag=false},function(t)return t end):find("checkbox[",1,true)~=nil}
    s.fields[2].key="n";r.duplicate=not M.validate(s)
    s.fields[2].key="flag";s.fields[1].default=99;r.bad_default=not M.validate(s)
    s.fields[1].default=2;s.fields[3].kind="lua";r.unsupported=not M.validate(s)
    r.zero=M.decode({version=1,title="Read",field_count=0},{})~=nil
    return r
end
return M
