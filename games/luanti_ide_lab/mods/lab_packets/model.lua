-- Bounded, deterministic, in-memory packet execution model. No external effects.
local M={}
local function id(x) return type(x)=="string" and #x<=64 and x:match("^[%w_.%-]+$")~=nil end
local function valid(t,v)
    if t=="integer" then return type(v)=="number" and v==v and math.abs(v)<=1e9 and v%1==0 end
    if t=="boolean" then return type(v)=="boolean" end
    if t=="text" then return type(v)=="string" and #v<=1024 end
    return false
end
local function copy(v) if type(v)~="table" then return v end;local t={} for k,x in pairs(v) do t[k]=copy(x) end;return t end
function M.new()
    local queues,packets,jobs={},{},{}
    local seq,tick=0,0
    local api={}
    local function count(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
    local function allocate(prefix) seq=seq+1;return prefix..seq end
    function api.queue(name,typ,capacity)
        if not id(name) or queues[name] or count(queues)>=16 or not (typ=="integer" or typ=="boolean" or typ=="text") or type(capacity)~="number" or capacity%1~=0 or capacity<1 or capacity>64 then return nil,"invalid_queue" end
        queues[name]={type=typ,capacity=capacity,items={}};return true
    end
    function api.push(name,value)
        local q=queues[name]
        if not q or not valid(q.type,value) then return nil,"invalid_packet" end
        if #q.items>=q.capacity then return nil,"backpressure" end
        if count(packets)>=512 then return nil,"history_limit" end
        local k=allocate("p");tick=tick+1
        packets[k]={id=k,type=q.type,value=value,created_tick=tick,parents={},operation="input"}
        q.items[#q.items+1]=k;return k
    end
    function api.begin(source,dest,operation)
        local q,o=queues[source],queues[dest]
        if not q or not o or source==dest or q.type~=o.type or (operation~="copy" and operation~="increment") or (operation=="increment" and q.type~="integer") then return nil,"invalid_operation" end
        if not q.items[1] then return nil,"empty" end
        if q.reserved then return nil,"reserved" end
        if #o.items>=o.capacity then return nil,"backpressure" end
        if count(jobs)>=256 then return nil,"job_limit" end
        local k=allocate("j");q.reserved=k;jobs[k]={id=k,source=source,dest=dest,input=q.items[1],operation=operation,status="reserved"};return k
    end
    function api.cancel(k)
        local j=jobs[k];if not j or j.status~="reserved" then return nil,"not_reserved" end
        queues[j.source].reserved=nil;j.status="cancelled";return true
    end
    function api.commit(k)
        local j=jobs[k];if not j then return nil,"unknown_job" end
        if j.status=="completed" then return j.output,"duplicate" end
        if j.status~="reserved" then return nil,"not_reserved" end
        local q,o=queues[j.source],queues[j.dest]
        if q.reserved~=k or q.items[1]~=j.input then return nil,"stale_reservation" end
        if #o.items>=o.capacity then return nil,"backpressure" end
        if count(packets)>=512 then return nil,"history_limit" end
        local input=packets[j.input];local value=input.value
        if j.operation=="increment" then value=value+1 end
        if not valid(o.type,value) then return nil,"invalid_output" end
        local p=allocate("p");tick=tick+1
        packets[p]={id=p,type=o.type,value=value,created_tick=tick,parents={input.id},operation=j.operation}
        table.remove(q.items,1);q.reserved=nil;o.items[#o.items+1]=p;j.status="completed";j.output=p;return p
    end
    function api.snapshot() return copy({queues=queues,packets=packets,jobs=jobs,tick=tick}) end
    return api
end
function M.selftest()
    local a=M.new();local r={}
    r.queues=a.queue("a","integer",2) and a.queue("b","integer",1) and a.queue("c","boolean",1)
    local p=a.push("a",4);local q=a.push("a",7)
    local full,reason=a.push("a",9);r.capacity=not full and reason=="backpressure"
    r.type=not a.push("c",1) and not a.begin("a","c","copy")
    local j=a.begin("a","b","increment");r.reservation=j~=nil and not a.begin("a","b","increment") and a.snapshot().queues.a.items[1]==p
    r.cancel=a.cancel(j)==true and a.snapshot().queues.a.items[1]==p and not a.commit(j)
    j=a.begin("a","b","increment");local result=a.commit(j);local s=a.snapshot()
    r.commit=result~=nil and s.queues.a.items[1]==q and s.queues.b.items[1]==result and s.packets[result].value==5
    r.lineage=s.packets[result].parents[1]==p and s.packets[result].operation=="increment"
    local duplicate,why=a.commit(j);r.dedup=duplicate==result and why=="duplicate" and #a.snapshot().queues.b.items==1
    r.backpressure=not a.begin("a","b","copy") and a.snapshot().queues.a.items[1]==q
    s.packets[result].value=99;r.copy=a.snapshot().packets[result].value==5
    local b=M.new();b.queue("a","integer",2);b.queue("b","integer",1);local p2=b.push("a",1e9);local j2=b.begin("a","b","increment")
    r.invalid_output=not b.commit(j2) and b.snapshot().queues.a.items[1]==p2 and b.snapshot().jobs[j2].status=="reserved"
    local c=M.new();c.queue("a","integer",1);c.queue("b","integer",1);local p3=c.push("a",1);local j3=c.begin("a","b","copy");c.push("b",2)
    local blocked,err=c.commit(j3);r.commit_backpressure=not blocked and err=="backpressure" and c.snapshot().queues.a.items[1]==p3
    return r
end
return M
