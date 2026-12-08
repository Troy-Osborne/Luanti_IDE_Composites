-- Transport-agnostic binding configuration and response lifecycle.
local M={}
function M.validate(b)
    if type(b)~="table" or (b.provider~="native" and b.provider~="host") or type(b.capability)~="string" or #b.capability>128 or not b.capability:match("^[%w_.%-]+$") or type(b.args)~="string" or #b.args>16384 or not b.args:match("^%s*{") then return nil,"invalid_binding" end
    return {provider=b.provider,capability=b.capability,args=b.args}
end
function M.new()
    local seq=0;local pending=nil;local sample=nil
    local a={}
    function a.begin(binding,mode)
        if pending then return nil,"busy" end
        local b,why=M.validate(binding);if not b then return nil,why end
        if mode~="read" and mode~="invoke" then return nil,"invalid_mode" end
        seq=seq+1;pending={id=seq,binding=b,mode=mode};return seq
    end
    function a.finish(id,status,value,now)
        if not pending or pending.id~=id then return nil,"stale_response" end
        local req=pending;pending=nil
        sample={id=id,capability=req.binding.capability,status=status,value=value,time=now}
        return true
    end
    function a.invalidate() pending=nil;sample=nil end
    function a.busy() return pending~=nil end
    function a.sample() return sample end
    return a
end
function M.selftest()
    local b={provider="host",capability="math.add",args='{"a":2,"b":3}'}
    local a=M.new();local id=a.begin(b,"read");local results={valid=M.validate(b)~=nil,busy=not a.begin(b,"read")}
    results.stale=not a.finish(id+1,"ok",5,1) and a.busy()
    results.finish=a.finish(id,"ok",5,2)==true and a.sample().value==5 and not a.busy()
    local t=a.begin(b,"invoke");a.invalidate();results.invalidate=not a.finish(t,"ok",9,3) and a.sample()==nil
    results.bad_provider=not M.validate({provider="remote",capability="x",args="{}"})
    results.bad_args=not M.validate({provider="host",capability="x",args="[]"})
    return results
end
return M
