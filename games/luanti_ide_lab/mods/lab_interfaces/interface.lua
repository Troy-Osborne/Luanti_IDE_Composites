-- Provider registry and inert formspec renderer. Trusted providers only.
local descriptor = ...
local M = {}
local function integer(v)
    return type(v)=="number" and v==v and math.abs(v)<=1000000000 and v%1==0
end
local function copy_values(d,values)
    if type(values)~="table" then return nil end
    local result={}
    for _,c in ipairs(d.controls) do
        if c.resource then
            local v=values[c.resource]
            if type(v)=="number" and v==v and math.abs(v)<=1e100 then
                result[c.resource]=v
            elseif type(v)=="string" and #v<=256 and not v:find("%c") and c.kind=="readout" then
                result[c.resource]=v
            else return nil end
            if c.kind=="integer" and not integer(v) then return nil end
        end
    end
    return result
end
function M.new()
    local providers={}
    local tickets=setmetatable({}, {__mode="k"})
    local api={}
    function api.register(id,d,p)
        local clean,err=descriptor.validate(d)
        if not clean then return nil,err end
        if id~=clean.id or providers[id] then return nil,"duplicate_or_mismatched_provider" end
        if type(p)~="table" or type(p.snapshot)~="function" or
            type(p.authorize)~="function" or type(p.apply)~="function" then
            return nil,"invalid_provider"
        end
        providers[id]={d=clean,snapshot=p.snapshot,authorize=p.authorize,apply=p.apply}
        return true
    end
    local function snapshot(p,object,actor)
        local ok,s=pcall(p.snapshot,object,actor)
        if not ok or type(s)~="table" or s.id~=object or
            not integer(s.revision) or s.revision<0 then return nil,"unavailable" end
        local values=copy_values(p.d,s.values)
        if not values then return nil,"invalid_snapshot" end
        return {id=s.id,revision=s.revision,values=values}
    end
    function api.open(id,object,actor)
        local p=providers[id]
        if not p or type(object)~="string" or type(actor)~="string" then return nil,"unknown_provider" end
        local s,err=snapshot(p,object,actor)
        if not s then return nil,err end
        -- Copy for rendering; authoritative ticket state stays in the registry.
        local ticket={}
        tickets[ticket]={p=p,object=object,actor=actor,revision=s.revision}
        return ticket,{descriptor=assert(descriptor.validate(p.d)),snapshot=s}
    end
    function api.dispatch(ticket,actor,control,raw)
        local t=tickets[ticket]
        if not t or t.actor~=actor then return nil,"invalid_ticket" end
        tickets[ticket]=nil -- single use, including rejected requests
        local s,err=snapshot(t.p,t.object,actor)
        if not s then return nil,err end
        local request,why=descriptor.request(t.p.d,control,raw,t.revision,s.revision)
        if not request then return nil,why end
        local allowed,grant=pcall(t.p.authorize,t.object,actor,request)
        if not allowed or grant~=true then return nil,"denied" end
        -- Provider must atomically recheck revision and authority at application.
        local ok,result,reason=pcall(t.p.apply,t.object,actor,request)
        if not ok then return nil,"provider_error" end
        if result~=true then return nil,reason or "provider_rejected" end
        return true
    end
    function api.close(ticket) tickets[ticket]=nil end
    return api
end
local PAGE=4
function M.render(view,page,escape,message)
    local d,s=view.descriptor,view.snapshot
    local pages=math.max(1,math.ceil(#d.controls/PAGE))
    page=math.max(1,math.min(pages,page or 1))
    local out={"formspec_version[4]size[13,10.5]",
        "label[0.5,0.45;"..escape(d.title).."]",
        "label[0.5,1.05;"..escape("Object "..s.id.." | revision "..s.revision).."]",
        "textarea[0.5,1.5;12,1.15;;Purpose;"..escape(d.help).."]"}
    local map={}
    for i=(page-1)*PAGE+1,math.min(page*PAGE,#d.controls) do
        local c=d.controls[i]
        local y=3+(i-(page-1)*PAGE-1)*1.25
        local key="act_"..i
        if c.kind=="readout" then
            out[#out+1]="label[0.5,"..y..";"..escape(c.label..": "..tostring(s.values[c.resource])).."]"
            out[#out+1]="label[0.5,"..(y+0.38)..";"..escape(c.help:sub(1,90)).."]"
        elseif c.kind=="integer" then
            out[#out+1]="field[0.5,"..y..";7.8,0.8;input_"..i..";"..escape(c.label)..
                ";"..escape(tostring(s.values[c.resource])).."]"
            out[#out+1]="button[8.6,"..y..";3.8,0.8;"..key..";Apply]"
            out[#out+1]="tooltip["..key..";"..escape(c.help).."]"
            map[key]={id=c.id,input="input_"..i}
        else
            out[#out+1]="button[0.5,"..y..";8,0.8;"..key..";"..escape(c.label).."]"
            out[#out+1]="tooltip["..key..";"..escape(c.help).."]"
            map[key]={id=c.id}
        end
    end
    out[#out+1]="label[0.5,8.05;"..escape(message or "Use a control or inspect its help. Nothing runs merely by opening this form.").."]"
    out[#out+1]="button[0.5,8.65;2,0.8;prev;Previous]button[2.7,8.65;2,0.8;next;Next]"
    out[#out+1]="label[5,9;"..page.." / "..pages.."]"
    out[#out+1]="button[6.6,8.65;3.3,0.8;confirm;Confirm interface]"
    out[#out+1]="button_exit[10.1,8.65;2.3,0.8;close;Close]"
    out[#out+1]="button[0.5,9.6;3,0.7;help;Help / Why]"
    return table.concat(out),map,page,pages
end
function M.decode(map,fields)
    local found=nil
    for key,entry in pairs(map) do
        if fields[key] then
            if found then return nil,"multiple_actions" end
            found=entry
        end
    end
    if not found then return nil,"no_action" end
    return found.id,found.input and (fields[found.input] or "") or nil
end
return M
