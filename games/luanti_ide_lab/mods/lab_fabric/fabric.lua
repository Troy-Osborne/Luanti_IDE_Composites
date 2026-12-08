-- Pure Lua synchronous dataflow: all inputs see the previous tick's outputs.
-- Registered operations are trusted code, not executable user descriptors.
local M={}
local function int(x) return type(x)=="number" and x==x and math.abs(x)<=1000000000 and x%1==0 end
local function finite(x) return type(x)=="number" and x==x and math.abs(x)<=1e100 end
local function id(s) return type(s)=="string" and #s<=64 and s:match("^[%w_][%w_.%-]*$")~=nil end
local function clone(t) local o={} for k,v in pairs(t) do o[k]=v end return o end
local function sorted(t) local a={} for k in pairs(t) do a[#a+1]=k end table.sort(a) return a end
function M.registry()
    local r={types={},ops={}}
    function r.type(name,validate)
        if not id(name) or r.types[name] or type(validate)~="function" then return nil,"invalid_type" end
        r.types[name]=validate; return true
    end
    function r.valid(name,v)
        local f=r.types[name]
        if not f then return false end
        local ok,yes=pcall(f,v)
        return ok and yes==true
    end
    function r.operation(name,spec)
        if not id(name) or r.ops[name] or type(spec)~="table" or type(spec.run)~="function" then return nil,"invalid_operation" end
        local clean={run=spec.run,inputs={},outputs={},params={}}
        for _,k in ipairs({"inputs","outputs","params"}) do
            if type(spec[k])~="table" then return nil,"invalid_ports" end
            local n=0
            for port,p in pairs(spec[k]) do
                n=n+1
                if n>16 or not id(port) or type(p)~="table" or not r.valid(p.type,p.default) then return nil,"invalid_port" end
                -- This initial runtime supports immutable scalar values only.
                if type(p.default)~="number" and type(p.default)~="string" and type(p.default)~="boolean" then return nil,"non_scalar" end
                clean[k][port]={type=p.type,default=p.default}
            end
        end
        r.ops[name]=clean; return true
    end
    assert(r.type("integer",int))
    assert(r.type("number",finite))
    assert(r.type("boolean",function(v) return type(v)=="boolean" end))
    assert(r.type("text",function(v) return type(v)=="string" and #v<=1024 end))
    local function p(default,typ) return {type=typ or "integer",default=default} end
    assert(r.operation("source",{inputs={},outputs={out=p(0)},params={value=p(2)},run=function(i,p) return {out=p.value} end}))
    assert(r.operation("scale",{inputs={input=p(0)},outputs={out=p(0)},params={factor=p(3)},run=function(i,p) return {out=i.input*p.factor} end}))
    assert(r.operation("memory",{inputs={input=p(0)},outputs={out=p(0)},params={},run=function(i) return {out=i.input} end}))
    assert(r.operation("increment",{inputs={input=p(0)},outputs={out=p(0)},params={},run=function(i) return {out=i.input+1} end}))
    assert(r.operation("positive",{inputs={input=p(0)},outputs={out=p(false,"boolean")},params={},run=function(i) return {out=i.input>0} end}))
    return r
end
function M.new(reg)
    local g={nodes={},links={},tick=0,revision=0}
    local a={}
    local function valid_scalar(typ,v)
        local k=type(v)
        return (k=="string" or k=="number" or k=="boolean") and reg.valid(typ,v)
    end
    function a.add(name,kind)
        if not id(name) or g.nodes[name] or not reg.ops[kind] or #sorted(g.nodes)>=32 then return nil,"invalid_node" end
        local spec=reg.ops[kind]; local n={kind=kind,params={},outputs={}}
        for k,p in pairs(spec.params) do n.params[k]=p.default end
        for k,p in pairs(spec.outputs) do n.outputs[k]=p.default end
        g.nodes[name]=n; g.revision=g.revision+1; return true
    end
    function a.set(name,key,value)
        local n=g.nodes[name]; local p=n and reg.ops[n.kind].params[key]
        if not p or not valid_scalar(p.type,value) then return nil,"invalid_parameter" end
        if n.params[key]~=value then n.params[key]=value;g.revision=g.revision+1 end
        return true
    end
    function a.connect(from,out,to,input)
        local n,m=g.nodes[from],g.nodes[to]
        local o=n and reg.ops[n.kind].outputs[out];local i=m and reg.ops[m.kind].inputs[input]
        if not o or not i then return nil,"unknown_port" end
        if o.type~=i.type then return nil,"type_mismatch" end
        for _,l in ipairs(g.links) do
            if l.to==to and l.input==input then
                if l.from==from and l.out==out then return true end
                return nil,"input_already_connected"
            end
        end
        if #g.links>=64 then return nil,"link_limit" end
        g.links[#g.links+1]={from=from,out=out,to=to,input=input};g.revision=g.revision+1;return true
    end
    function a.disconnect(to,input)
        for i,l in ipairs(g.links) do if l.to==to and l.input==input then table.remove(g.links,i);g.revision=g.revision+1;return true end end
        return nil,"not_connected"
    end
    function a.remove(name)
        if not g.nodes[name] then return nil,"unknown_node" end
        for i=#g.links,1,-1 do local l=g.links[i];if l.to==name or l.from==name then table.remove(g.links,i) end end
        g.nodes[name]=nil;g.revision=g.revision+1;return true
    end
    function a.step()
        local next_values={}
        for _,name in ipairs(sorted(g.nodes)) do
            local n=g.nodes[name];local spec=reg.ops[n.kind];local inputs={}
            for k,p in pairs(spec.inputs) do inputs[k]=p.default end
            for _,l in ipairs(g.links) do if l.to==name then inputs[l.input]=g.nodes[l.from].outputs[l.out] end end
            local ok,out=pcall(spec.run,inputs,clone(n.params))
            if not ok or type(out)~="table" then return nil,"operation_failed:"..name end
            local clean={}
            for k,p in pairs(spec.outputs) do
                if not valid_scalar(p.type,out[k]) then return nil,"invalid_output:"..name end
                clean[k]=out[k]
            end
            for k in pairs(out) do if not spec.outputs[k] then return nil,"unexpected_output:"..name end end
            next_values[name]=clean
        end
        for name,out in pairs(next_values) do g.nodes[name].outputs=out end
        g.tick=g.tick+1;g.revision=g.revision+1;return true
    end
    function a.snapshot()
        local s={version=1,tick=g.tick,revision=g.revision,nodes={},links={}}
        for k,n in pairs(g.nodes) do s.nodes[k]={kind=n.kind,params=clone(n.params),outputs=clone(n.outputs)} end
        for i,l in ipairs(g.links) do s.links[i]=clone(l) end
        return s
    end
    function a.restore(s)
        if type(s)~="table" or s.version~=1 or not int(s.tick) or s.tick<0 or not int(s.revision) or s.revision<0 then return nil,"invalid_snapshot" end
        -- Luanti serializes empty tables as JSON null. Only empty collections may be absent.
        local nodes,links=s.nodes,s.links
        if nodes==nil then nodes={} end
        if links==nil then links={} end
        if type(nodes)~="table" or type(links)~="table" then return nil,"invalid_snapshot" end
        local fresh=M.new(reg)
        for name,n in pairs(nodes) do
            if type(n)~="table" or not fresh.add(name,n.kind) or type(n.outputs)~="table" then return nil,"invalid_node" end
            local spec=reg.ops[n.kind]
            local params=n.params
            if params==nil then params={} end
            if type(params)~="table" then return nil,"invalid_parameter" end
            for k in pairs(spec.params) do if not fresh.set(name,k,params[k]) then return nil,"invalid_parameter" end end
            for k,p in pairs(spec.outputs) do if not valid_scalar(p.type,n.outputs[k]) then return nil,"invalid_output" end end
            for k in pairs(params) do if not spec.params[k] then return nil,"unknown_parameter" end end
            for k in pairs(n.outputs) do if not spec.outputs[k] then return nil,"unknown_output" end end
        end
        local count=0
        for k in pairs(links) do if not int(k) or k<1 or k>#links then return nil,"invalid_links" end count=count+1 end
        if count~=#links or count>64 then return nil,"invalid_links" end
        for _,l in ipairs(links) do if type(l)~="table" or not fresh.connect(l.from,l.out,l.to,l.input) then return nil,"invalid_link" end end
        local candidate=fresh.snapshot()
        if #candidate.links~=count then return nil,"duplicate_link" end
        for name,n in pairs(nodes) do candidate.nodes[name].outputs=clone(n.outputs) end
        g={nodes=candidate.nodes,links=candidate.links,tick=s.tick,revision=s.revision};return true
    end
    return a
end
function M.selftest()
    local r=M.registry();local g=M.new(r);local results={}
    local function check(name,ok) results[name]=ok==true end
    check("create",g.add("a","source") and g.add("b","scale") and g.add("c","memory") and g.add("flag","positive"))
    check("connect",g.connect("a","out","b","input") and g.connect("b","out","c","input") and g.connect("a","out","flag","input"))
    local bad,reason=g.connect("flag","out","c","input");check("types",not bad and reason=="type_mismatch")
    local duplicate,why=g.connect("a","out","c","input");check("single_writer",not duplicate and why=="input_already_connected")
    check("tick_one",g.step() and g.snapshot().nodes.b.outputs.out==0)
    check("tick_two",g.step() and g.snapshot().nodes.b.outputs.out==6 and g.snapshot().nodes.flag.outputs.out==true)
    check("tick_three",g.step() and g.snapshot().nodes.c.outputs.out==6)
    check("parameter",g.set("a","value",7) and not g.set("a","value","7"))
    local s=g.snapshot(); local restored=M.new(r)
    check("restore",restored.restore(s) and restored.snapshot().tick==3 and restored.snapshot().nodes.c.outputs.out==6)
    s.nodes.a.params.value=99;check("copy",g.snapshot().nodes.a.params.value==7 and restored.snapshot().nodes.a.params.value==7)
    local f=M.new(r);f.add("loop","increment");f.connect("loop","out","loop","input")
    check("feedback",f.step() and f.step() and f.snapshot().nodes.loop.outputs.out==2)
    local o=M.new(r);o.add("a","source");o.add("b","scale");o.connect("a","out","b","input")
    o.set("a","value",1000000000);o.set("b","factor",1000000000);o.step()
    local before=o.snapshot();check("atomic_failure",not o.step() and o.snapshot().tick==before.tick and o.snapshot().nodes.a.outputs.out==before.nodes.a.outputs.out)
    check("disconnect",g.disconnect("c","input") and not g.disconnect("c","input"))
    check("remove",g.remove("a") and #g.snapshot().links==0)
    local empty=M.new(r);check("empty_json_restore",empty.restore({version=1,tick=0,revision=0}) and not next(empty.snapshot().nodes))
    local scalar=M.new(r);check("empty_params_restore",scalar.restore({version=1,tick=2,revision=3,nodes={m={kind="memory",outputs={out=7}}}}) and scalar.snapshot().nodes.m.outputs.out==7)
    return results
end
return M
