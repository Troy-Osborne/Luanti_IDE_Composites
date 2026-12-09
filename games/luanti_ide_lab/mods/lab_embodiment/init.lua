local mt = minetest
local path = mt.get_modpath(mt.get_current_modname())
local topology = dofile(mt.get_modpath("lab_fabric") .. "/assembly.lua")
local values = dofile(path .. "/values.lua")
local machines = dofile(mt.get_modpath("lab_machines") .. "/model.lua")
local rig = assert(loadfile(path .. "/rig.lua"))(values, topology, machines)
local vm = assert(loadfile(path .. "/vm.lua"))(values)
local snn = assert(loadfile(path .. "/snn.lua"))(values)
local model = assert(loadfile(path .. "/body.lua"))(values, rig, vm, snn)
local examples = dofile(path .. "/examples.lua")

local session = mt.sha1(tostring(os.time()) .. "-" .. mt.get_us_time() .. "-" .. mt.get_worldpath())
local seq = 0
local function log(event, data)
    seq = seq + 1
    data.build, data.stage, data.session = "LAB-010", "EMBODIMENT", session
    data.seq, data.event = seq, event
    mt.log("action", "[IDE-LAB] " .. mt.write_json(data))
end

log("boot", {})
local world = assert(loadfile(path .. "/world.lua"))(mt, values, rig, model, mt.get_mod_storage(), log, lab_machines.overlaps)
local external_enabled = mt.settings:get_bool("lab_embodiment.external", false)
local http = external_enabled and mt.request_http_api and mt.request_http_api()
local transport = assert(loadfile(path .. "/transport.lua"))(mt, values, session, http, log)
if external_enabled then log("relay_configured", {ready = transport.enabled()}) end
local render = assert(loadfile(path .. "/render.lua"))(mt, rig, world)
assert(loadfile(path .. "/ui.lua"))(mt, values, rig, world, transport, render, topology, examples)

-- Trusted mods may host applications without using a formspec or the Python relay.
local function access(action)
    return function(id, ...)
        local body = world.get(id)
        if not body then return nil, "unknown_body" end
        return action(body, ...)
    end
end
lab_embodiment = {
    deploy = world.add,
    catalog = world.catalog,
    inspect = access(world.view),
    observe = access(world.observe),
    step = access(world.step),
    start = access(world.start),
    pause = access(world.pause),
    configure = access(world.configure),
    stage = access(world.stage),
    accept = access(world.accept),
    reset = access(world.reset),
    remove = access(world.remove),
}

local elapsed = 0
mt.register_globalstep(function(dtime)
    elapsed = elapsed + dtime
    if elapsed < 0.25 then return end
    elapsed = 0
    world.run_local()
    if transport.enabled() then transport.poll(world.frames(), world.deliver) end
    render.update()
end)
mt.register_on_shutdown(function() log("shutdown", {}) end)

mt.register_on_mods_loaded(function()
    local checks = assert(loadfile(path .. "/checks.lua"))(values, rig, vm, snn, model, topology, examples)
    local ok, results = pcall(checks, function(value)
        return mt.parse_json(assert(mt.write_json(value)))
    end)
    if not ok then
        mt.log("error", "[lab_embodiment] automatic check error: " .. tostring(results))
        results = {engine_checks = false}
    end
    local passed, required = 0, 0
    for _, name in ipairs(values.keys(results)) do
        local pass = results[name] == true
        required = required + 1
        if pass then passed = passed + 1 end
        log("auto_check", {id = name, status = pass and "PASS" or "FAIL"})
    end
    log("auto_summary", {passed = passed, required = required, status = passed == required and "PASS" or "FAIL"})
end)
