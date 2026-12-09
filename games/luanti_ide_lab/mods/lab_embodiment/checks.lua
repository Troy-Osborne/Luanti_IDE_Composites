-- Shared automatic checks run in Lua and at engine boot without changing the world.
local values, rig, vm, snn, model, topology, examples = ...
local function close(a, b) return math.abs(a - b) < 1e-8 end

local function tests(roundtrip)
    local result = {}
    local sample = topology.example()
    local blue = values.copy(sample)
    blue.parts.slider = {
        position = {x = 3, y = 0, z = 0},
        anchors = {left = {x = -0.5, y = 0, z = 0}},
    }
    blue.joints[3] = {id = "stage", a = "slider", b = "tip", anchor_a = "left", anchor_b = "right", kind = "slider"}
    local articulated = assert(rig.compile(blue, true))
    local origin = {x = 10, y = 1, z = 20}
    local pose = rig.pose(articulated, origin, {["joint.motor"] = 1, ["joint.stage"] = -0.5})
    result.articulated_chain = #articulated.moving == 2 and pose.core.position.x == 10
        and close(pose.slider.position.x, 10.5) and close(pose.slider.position.z, 23) and close(pose.arm.position.z, 20.5)
    result.fixed_cluster = close(pose.tip.position.z - pose.arm.position.z, 1) and close(pose.tip.yaw, pose.arm.yaw)
    blue.joints[4] = {id = "cycle", a = "core", b = "slider", anchor_a = "left", anchor_b = "left", kind = "hinge"}
    local cycle, reason = rig.compile(blue, true)
    result.closed_moving_loop_rejected = not cycle and reason == "moving_joints_must_form_a_tree"
    blue.joints[4], blue.joints[3] = nil, nil
    result.disconnected_rejected = rig.compile(blue, false) == nil
    result.blueprint_copy = articulated.blueprint.joints[3].id == "stage" and #articulated.moving == 2

    local spec = {
        name = "Fixture", owner = "fixture", project = "p1", source = "project-p1",
        home = origin, blueprint = sample, driver = "manual", mobile = true,
    }
    local manual = assert(model.create(spec))
    local space = function(pos) return pos.x <= origin.x or nil, "terrain_blocked" end
    local observed = model.observe(manual, space)
    result.probes = observed.sensors["probe.east"] == 0 and observed.sensors["probe.west"] == 1
    local blocked = assert(model.next(manual, observed, {["drive.x"] = 1, ["joint.motor"] = 0.4}, space))
    result.atomic_block = blocked.blocked and blocked.tick == 1 and blocked.position.x == origin.x
        and blocked.joints["joint.motor"] == 0 and manual.state.tick == 0
    local moved = assert(model.next(manual, observed, {["drive.x"] = -1, ["joint.motor"] = 0.4}, space))
    result.manual_actuation = not moved.blocked and moved.position.x == origin.x - 0.5 and moved.joints["joint.motor"] == 0.4
    result.undeclared_actuator_rejected = model.next(manual, observed, {drive = 1}, space) == nil
    result.signal_range_rejected = model.next(manual, observed, {["drive.x"] = 2}, space) == nil
    local unloaded, why = model.next(manual, observed, {}, function() return nil, "unloaded" end)
    result.unloaded_does_not_tick = not unloaded and why == "unloaded" and manual.state.tick == 0

    spec.driver, spec.program = "vm", examples.program("register", "joint.motor")
    local machine = assert(model.create(spec))
    local first = assert(model.next(machine, observed, nil, space))
    local checkpoint = values.copy(model.checkpoint(machine, first))
    local restored = assert(model.restore(roundtrip and roundtrip(checkpoint) or checkpoint))
    local second = assert(model.next(restored, observed, nil, space))
    result.register_memory = first.memory[1] == 0.65 and first.joints["joint.motor"] == 0.65
        and second.tick == 2 and second.memory[1] == 0 and second.joints["joint.motor"] == 0
    checkpoint.state.memory[1] = 1e20
    result.bad_checkpoint_rejected = model.restore(checkpoint) == nil
    spec.program.code[1] = {op = "abs", dst = 1, a = 1}
    result.unset_register_rejected = model.create(spec) == nil
    spec.program.code = {
        {op = "const", value = 1000000, dst = 1},
        {op = "mul", a = 1, b = 1, dst = 2},
    }
    local overflow = assert(model.create(spec))
    local over, overflow_reason = model.next(overflow, observed, nil, space)
    result.vm_arithmetic_bounded = not over and overflow_reason == "invalid_value@2" and overflow.state.tick == 0
    spec.program.code = {{op = "input", dst = 1, port = "fake"}}
    result.unbound_input_rejected = model.create(spec) == nil
    spec.program.code = {}
    for i = 1, 257 do spec.program.code[i] = {op = "const", dst = 1, value = 0} end
    result.instruction_budget = model.create(spec) == nil
    spec.program = {version = 1, kind = "register", slots = 1, code = {
        {op = "const", dst = 1, value = 0.8},
        {op = "store", slot = 1, a = 1},
        {op = "load", slot = 1, dst = 2},
        {op = "output", port = "joint.motor", a = 2},
    }}
    local buffered = assert(model.create(spec))
    local buffer_step = assert(model.next(buffered, observed, nil, space))
    result.vm_read_previous = buffer_step.memory[1] == 0.8 and buffer_step.joints["joint.motor"] == 0

    local network = {
        version = 1, kind = "lif",
        neurons = {
            {id = "sense", bias = 0, leak = 1, threshold = 1},
            {id = "motor", bias = 0, leak = 1, threshold = 1},
        },
        inputs = {{port = "probe.west", to = "sense", weight = 1}},
        connections = {{from = "sense", to = "motor", weight = 1}},
        outputs = {["joint.motor"] = {neuron = "motor", on = 1, off = -1}},
    }
    spec.program = network
    local brain = assert(model.create(spec))
    local sensing = assert(model.next(brain, observed, nil, space))
    local brain_snapshot = values.copy(model.checkpoint(brain, sensing))
    local resumed = assert(model.restore(roundtrip and roundtrip(brain_snapshot) or brain_snapshot))
    local motor = assert(model.next(resumed, observed, nil, space))
    result.neural_recurrence = sensing.memory[2] == 1 and sensing.memory[4] == 0 and sensing.joints["joint.motor"] == -1
        and motor.memory[4] == 1 and motor.joints["joint.motor"] == 1
    network.connections[1].from = "missing"
    result.neural_unknown_edge_rejected = model.create(spec) == nil

    spec.blueprint = {version = 1, core = "core", parts = {core = {position = {x = 0, y = 0, z = 0}, anchors = {}}}, joints = {}}
    spec.driver, spec.program, spec.mobile = "manual", nil, false
    local core = assert(model.create(spec))
    local core_snapshot = values.copy(model.checkpoint(core))
    if roundtrip then core_snapshot = roundtrip(core_snapshot) end
    local decoded = model.restore(core_snapshot)
    result.empty_collections = decoded ~= nil and #decoded.rig.moving == 0 and next(decoded.state.joints) == nil
    return result
end

return tests
