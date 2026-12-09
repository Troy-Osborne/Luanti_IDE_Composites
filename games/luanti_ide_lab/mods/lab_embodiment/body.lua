-- Canonical deployment and checkpoint model. Engine objects are only views of this state.
local values, rig, vm, snn = ...
local M = {}
local world_limit, tick_limit = 29900, 1000000000
local compilers = {register = vm.compile, lif = snn.compile}
local directions = {
    east = {x = 1, z = 0}, west = {x = -1, z = 0},
    north = {x = 0, z = -1}, south = {x = 0, z = 1},
}

local function valid_label(label)
    return type(label) == "string" and #label > 0 and #label <= 64 and not label:find("[%c]")
end

local function translate(position, x, z)
    return {x = position.x + x * rig.stride, y = position.y, z = position.z + z * rig.stride}
end

function M.create(spec)
    if type(spec) ~= "table" or not valid_label(spec.name) or not values.id(spec.owner)
        or not values.id(spec.project) or not values.id(spec.source)
        or not values.vector(spec.home, world_limit) or type(spec.mobile) ~= "boolean" then
        return nil, "invalid_body"
    end
    local compiled, why = rig.compile(spec.blueprint, spec.mobile)
    if not compiled then return nil, why end
    local driver = spec.driver
    if driver ~= "manual" and driver ~= "vm" and driver ~= "external" then return nil, "invalid_driver" end
    local machine
    if driver == "vm" then
        local compile = type(spec.program) == "table" and compilers[spec.program.kind]
        if not compile then return nil, "unknown_program_kind" end
        machine, why = compile(spec.program, compiled.sensors, compiled.actuators)
        if not machine then return nil, why end
    elseif driver == "external" and not values.id(spec.channel, 40) then
        return nil, "invalid_channel"
    end
    local joints = {}
    for _, edge in ipairs(compiled.moving) do joints[edge.port] = 0 end
    local home = values.position(spec.home)
    return {
        rig = compiled, machine = machine,
        spec = {
            name = spec.name, owner = spec.owner, project = spec.project, source = spec.source,
            home = home, mobile = spec.mobile, blueprint = compiled.blueprint, driver = driver,
            channel = driver == "external" and spec.channel or nil, program = machine and machine.program or nil,
        },
        state = {
            tick = 0, position = values.position(home), joints = joints, blocked = false,
            memory = machine and machine.initial() or {},
        },
    }
end

function M.checkpoint(body, state)
    return {version = 1, spec = body.spec, state = state or body.state}
end

function M.restore(checkpoint)
    if type(checkpoint) ~= "table" or checkpoint.version ~= 1 or type(checkpoint.state) ~= "table" then
        return nil, "invalid_checkpoint"
    end
    local body, why = M.create(checkpoint.spec)
    if not body then return nil, why end
    local state = checkpoint.state
    if not values.integer(state.tick, 0, tick_limit) or not values.vector(state.position, world_limit)
        or type(state.blocked) ~= "boolean" or state.position.y ~= body.spec.home.y
        or (not body.spec.mobile and (state.position.x ~= body.spec.home.x or state.position.z ~= body.spec.home.z)) then
        return nil, "invalid_state"
    end
    local joints, memory = state.joints, state.memory
    if joints == nil then joints = {} end
    if memory == nil then memory = {} end
    if type(joints) ~= "table" then return nil, "invalid_joint_state" end
    for port in pairs(body.state.joints) do
        if not values.number(joints[port], -1, 1) then return nil, "invalid_joint_state" end
    end
    for port in pairs(joints) do
        if body.state.joints[port] == nil then return nil, "invalid_joint_state" end
    end
    if body.machine then
        if not body.machine.valid_state(memory) then return nil, "invalid_vm_state" end
    elseif values.size(memory, 0) ~= 0 then
        return nil, "invalid_vm_state"
    end
    body.state = {
        tick = state.tick, position = values.position(state.position), blocked = state.blocked,
        joints = values.copy(joints), memory = values.copy(memory),
    }
    return body
end

function M.observe(body, space)
    local sensors = values.copy(body.state.joints)
    sensors.blocked = body.state.blocked and 1 or 0
    for name, direction in pairs(directions) do
        local target = translate(body.state.position, direction.x, direction.z)
        sensors["probe." .. name] = space(target, body.state.joints) and 1 or 0
    end
    local parts = {}
    for id, pose in pairs(rig.pose(body.rig, body.state.position, body.state.joints)) do
        parts[id] = values.position(pose.position)
        parts[id].yaw = -pose.yaw
    end
    return {position = values.position(body.state.position), sensors = sensors, parts = parts}
end

function M.next(body, observed, actions, space)
    local state = body.state
    if state.tick >= tick_limit then return nil, "tick_limit" end
    local memory = state.memory
    if body.machine then
        actions, memory = body.machine.step(memory, observed.sensors)
        if not actions then return nil, memory end
    end
    if type(actions) ~= "table" then return nil, "invalid_actions" end
    local joints = values.copy(state.joints)
    for port, value in pairs(actions) do
        if not body.rig.actuators[port] or not values.number(value, -1, 1) then return nil, "invalid_actuator_signal" end
        if joints[port] ~= nil then joints[port] = value end
    end
    local target = translate(state.position, actions["drive.x"] or 0, actions["drive.z"] or 0)
    local ok, why = space(target, joints)
    if not ok and why == "unloaded" then return nil, why end
    local next_state = {tick = state.tick + 1, memory = memory, blocked = not ok}
    next_state.position = ok and target or state.position
    next_state.joints = ok and joints or state.joints
    return next_state, values.copy(actions)
end

return M
