-- Pure route semantics; injected codecs and observations are the only adapters.
local M={}
M.operations={"identity","increment","double","uppercase","machine_pose","node_at"}
local known={} for _,v in ipairs(M.operations) do known[v]=true end
function M.name(v) return type(v)=="string" and #v>=1 and #v<=64 and v:match("^[%w_.%-]+$")~=nil end
local function bounded(v) return type(v)=="number" and v==v and math.abs(v)<=1e9 and v%1==0 end
function M.config(c)
    if type(c)~="table" or not M.name(c.route) or type(c.steps)~="table" or #c.steps~=3 then return nil,"invalid_route" end
    local steps={}
    for i=1,3 do if not known[c.steps[i]] then return nil,"unknown_operation" end;steps[i]=c.steps[i] end
    return {route=c.route,steps=steps}
end
function M.process(raw,steps,decode,encode,observe)
    if type(raw)~="string" or #raw>8192 then return nil,"invalid_payload" end
    local c,why=M.config({route="test",steps=steps});if not c then return nil,why end
    local value=raw
    for _,op in ipairs(c.steps) do
        if op~="identity" then
            local ok,obj=pcall(decode,value)
            if not ok or type(obj)~="table" then return nil,"expected_object" end
            local output
            if op=="increment" or op=="double" then
                if obj.kind~="integer" or not bounded(obj.value) then return nil,"expected_integer" end
                local n=op=="increment" and obj.value+1 or obj.value*2
                if not bounded(n) then return nil,"integer_overflow" end
                output={kind="integer",value=n}
            elseif op=="uppercase" then
                if obj.kind~="text" or type(obj.value)~="string" or #obj.value>4096 then return nil,"expected_text" end
                output={kind="text",value=string.upper(obj.value)}
            else
                if type(observe)~="function" then return nil,"observation_unavailable" end
                local success,result,err=pcall(observe,op,obj)
                if not success or type(result)~="table" then return nil,type(err)=="string" and err or "observation_unavailable" end
                output=result
            end
            local encoded,result=pcall(encode,output)
            if not encoded or type(result)~="string" or #result>8192 then return nil,"result_too_large_or_invalid" end
            value=result
        end
    end
    return value
end
function M.selftest()
    local function decode(s) if s=="four" then return {kind="integer",value=4} elseif s=="five" then return {kind="integer",value=5} elseif s=="max" then return {kind="integer",value=1e9} elseif s=="text" then return {kind="text",value="abc"} elseif s=="machine" then return {machine="m1"} end end
    local function encode(v) if v.kind=="integer" then if v.value==5 then return "five" end;return tostring(v.value) end;if v.kind=="text" then return v.value end;return "observed" end
    local r={}
    local steps={"increment","double","identity"}
    r.pipeline=M.process("four",steps,decode,encode)=="10"
    r.identity=M.process('{"a":[null,false,3]}',{"identity","identity","identity"},decode,encode)=='{"a":[null,false,3]}'
    r.type=not M.process("text",steps,decode,encode)
    r.overflow=not M.process("max",steps,decode,encode)
    r.text=M.process("text",{"uppercase","identity","identity"},decode,encode)=="ABC"
    r.observation=M.process("machine",{"machine_pose","identity","identity"},decode,encode,function(op,obj) return {machine=obj.machine} end)=="observed"
    r.missing=not M.process("machine",{"machine_pose","identity","identity"},decode,encode)
    r.route=not M.config({route="https://example.org",steps=steps})
    r.operation=not M.config({route="lab",steps={"shell","identity","identity"}})
    r.limit=not M.process(string.rep("x",8193),steps,decode,encode)
    local c=M.config({route="lab",steps=steps});steps[1]="identity";r.copy=c.steps[1]=="increment"
    return r
end
return M
