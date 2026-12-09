local mt = minetest
local storage = mt.get_mod_storage()
local home = {x = 0, y = 5, z = 0}
local wall = {x = 3, y = 5, z = 0}
local sweep_wall = {x = 2, y = 5, z = 1}
local done = false

mt.register_node("embodiment_fixture:wall", {description = "Fixture wall", tiles = {"unknown_node.png"}})

local function event(message) mt.log("action", "[embodiment fixture] " .. message) end
local function inspect(id) return assert(lab_embodiment.inspect(id)) end
local function finish(message)
    done = true
    event(message)
    mt.request_shutdown("Embodiment fixture complete", false, 0)
end

local function wait_for_proposal(id, companion, remaining)
    local body = inspect(id)
    if body.proposal then
        assert(body.state.tick == 1 and body.state.position.x == -0.5 and body.state.joints["joint.motor"] == 0.75)
        assert(body.spec.driver == "external" and not body.running)
        assert(not body.spec.blueprint.parts.pod and body.proposal.blueprint.parts.pod)
        assert(not lab_embodiment.start(id))
        assert(inspect(companion).state.tick > 0)
        mt.set_node(home, {name = "embodiment_fixture:wall"})
        local accepted, blocked = lab_embodiment.accept(id)
        assert(not accepted and blocked == "terrain_blocked" and inspect(id).proposal)
        mt.remove_node(home)
        local invalid, reason = lab_embodiment.stage(id, {program = {version = 1, kind = "invalid"}})
        assert(not invalid and reason == "unknown_program_kind" and inspect(id).proposal)
        assert(lab_embodiment.accept(id))
        local installed = inspect(id)
        assert(installed.spec.blueprint.parts.pod and installed.spec.program.kind == "lif")
        assert(installed.state.tick == 0 and installed.state.position.x == 0 and not installed.running)
        assert(lab_embodiment.step(id) and inspect(id).state.joints["joint.motor"] == -0.2)
        assert(lab_embodiment.step(id) and inspect(id).state.joints["joint.motor"] == 0.7)
        storage:set_string("body_id", id)
        storage:set_string("companion_id", companion)
        storage:set_int("companion_tick", inspect(companion).state.tick)
        finish("SESSION_ONE_PASS")
        return
    end
    assert(remaining > 0, "timed out awaiting reviewed controller proposal: " .. body.message)
    mt.after(0.1, wait_for_proposal, id, companion, remaining - 1)
end

local function first_session()
    local topology = dofile(mt.get_modpath("lab_fabric") .. "/assembly.lua")
    local spec = {
        name = "Fixture rover", owner = "fixture", project = "p1", source = "s1", home = home,
        blueprint = topology.example(), mobile = true, driver = "manual",
    }
    mt.set_node(wall, {name = "embodiment_fixture:wall"})
    local id = assert(lab_embodiment.deploy(spec))
    assert(not lab_embodiment.deploy(spec))
    assert(lab_embodiment.observe(id).sensors["probe.east"] == 0)
    assert(not lab_embodiment.step(id, {["not-a-port"] = 1}))
    assert(inspect(id).state.tick == 0)
    assert(lab_embodiment.step(id, {["drive.x"] = 1, ["joint.motor"] = 0.1}))
    local blocked = inspect(id)
    assert(blocked.state.blocked and blocked.state.position.x == 0 and blocked.state.joints["joint.motor"] == 0)
    mt.remove_node(wall)
    mt.set_node(sweep_wall, {name = "embodiment_fixture:wall"})
    assert(lab_embodiment.step(id, {["joint.motor"] = 1}))
    assert(inspect(id).state.blocked and inspect(id).state.joints["joint.motor"] == 0)
    mt.remove_node(sweep_wall)
    assert(lab_embodiment.step(id, {["drive.x"] = 1}))
    assert(inspect(id).state.position.x == 0.5)
    assert(lab_embodiment.configure(id, "external", "fixture"))
    assert(lab_embodiment.start(id))
    local companion = assert(lab_embodiment.deploy({
        name = "Local companion", owner = "fixture", project = "p2", source = "s2",
        home = {x = -6, y = 5, z = 0}, blueprint = topology.example(), mobile = false,
        driver = "vm", program = {version = 1, kind = "register", slots = 0, code = {
            {op = "const", value = 0, dst = 1},
            {op = "output", port = "joint.motor", a = 1},
        }},
    }))
    assert(lab_embodiment.start(companion))
    assert(lab_embodiment.catalog("p1")[1] == id and lab_embodiment.catalog("p2")[1] == companion)
    event("EXTERNAL_READY")
    wait_for_proposal(id, companion, 220)
end

local function second_session(id)
    local restored = inspect(id)
    local companion = inspect(storage:get_string("companion_id"))
    assert(companion.state.tick >= storage:get_int("companion_tick") and not companion.running)
    assert(restored.spec.project == "p1" and restored.spec.source == "s1" and restored.spec.blueprint.parts.pod)
    assert(restored.state.tick == 2 and restored.state.joints["joint.motor"] == 0.7 and not restored.running)
    assert(restored.state.memory[2] == 1 and #restored.trace == 0)
    assert(lab_embodiment.step(id))
    assert(inspect(id).state.tick == 3 and inspect(id).state.joints["joint.motor"] == -0.2)
    assert(lab_embodiment.reset(id) and inspect(id).state.tick == 0)
    assert(lab_embodiment.remove(id) and not lab_embodiment.inspect(id))
    finish("SESSION_TWO_PASS")
end

mt.after(0, function()
    mt.emerge_area({x = -8, y = 0, z = -8}, {x = 8, y = 8, z = 8}, function(_, _, remaining)
        if remaining ~= 0 then return end
        mt.after(0, function()
            mt.load_area({x = -8, y = 0, z = -8}, {x = 8, y = 8, z = 8})
            for _, x in ipairs({-8, 8}) do
                for _, z in ipairs({-8, 8}) do mt.forceload_block({x = x, y = 5, z = z}, true) end
            end
            local id = storage:get_string("body_id")
            if id == "" then first_session() else second_session(id) end
        end)
    end)
end)
mt.after(25, function() assert(done, "fixture did not finish") end)
