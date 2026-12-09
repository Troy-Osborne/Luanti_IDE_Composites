-- Authoritative body lifecycle. Engine terrain and storage are supplied by the mod.
local mt, values, rig, model, storage, log, workshop_overlap = ...
local M = {}
local bodies, occupied, next_id, generation = {}, 0, 0, 0
local max_bodies = 12
local prefix = "body:"

local function next_generation()
    generation = generation + 1
    return generation
end

local function set_epoch(body)
    body.generation = next_generation()
    body.frame = nil
end

local function bounds(body, position, joints)
    local result = {}
    for part, pose in pairs(rig.pose(body.rig, position, joints)) do
        result[part] = rig.bounds(pose)
    end
    return result
end

local function activate(id, body)
    body.id = id
    body.running = false
    body.trace = {}
    body.message = "Paused"
    body.bounds = bounds(body, body.state.position, body.state.joints)
    set_epoch(body)
    bodies[id] = body
    return body
end

local fields = (storage:to_table() or {}).fields or {}
for key, raw in pairs(fields) do
    local id, n = key:match("^body:(b(%d+))$")
    if id then
        occupied = occupied + 1
        next_id = math.max(next_id, tonumber(n) or 0)
        local ok, checkpoint = pcall(mt.parse_json, raw)
        local body = ok and model.restore(checkpoint)
        if body then
            activate(id, body)
        else
            log("restore_failed", {id = id})
        end
    end
end
next_id = math.max(next_id, storage:get_int("next_id"))

local function persist(id, body, state)
    local ok, encoded = pcall(mt.write_json, model.checkpoint(body, state))
    if not ok or not encoded then return nil, "checkpoint_encoding_failed" end
    local key = prefix .. id
    if not pcall(storage.set_string, storage, key, encoded) or storage:get_string(key) ~= encoded then
        return nil, "checkpoint_write_failed"
    end
    return true
end

local function space(body, position, joints)
    if not values.vector(position, 29900) then return nil, "world_boundary" end
    local boxes = bounds(body, position, joints)
    if workshop_overlap(boxes) then return nil, "body_blocked" end
    for _, box in pairs(boxes) do
        for y = math.floor(box.min.y + 0.5), math.ceil(box.max.y - 0.5) do
            for x = math.floor(box.min.x + 0.5), math.ceil(box.max.x - 0.5) do
                for z = math.floor(box.min.z + 0.5), math.ceil(box.max.z - 0.5) do
                    local pos = {x = x, y = y, z = z}
                    local node = mt.get_node_or_nil(pos)
                    if not node or node.name == "ignore" then return nil, "unloaded" end
                    if node.name ~= "air" or mt.is_protected(pos, body.spec.owner) then return nil, "terrain_blocked" end
                end
            end
        end
        for id, other in pairs(bodies) do
            if body.id ~= id then
                for _, other_box in pairs(other.bounds) do
                    if rig.overlap(box, other_box) then return nil, "body_blocked" end
                end
            end
        end
    end
    return true
end

local function in_loaded_map(body)
    local node = mt.get_node_or_nil(vector.round(body.state.position))
    return node and node.name ~= "ignore"
end

local function can_replace(body, replacement)
    replacement.id = body.id
    return space(replacement, replacement.state.position, replacement.state.joints)
end

local function replace(body, replacement)
    local ok, why = can_replace(body, replacement)
    if not ok then return nil, why end
    ok, why = persist(body.id, replacement)
    if not ok then return nil, why end
    activate(body.id, replacement)
    log("body_configured", {id = body.id, driver = replacement.spec.driver})
    return true
end

function M.add(spec)
    if occupied >= max_bodies then return nil, "body_limit" end
    local body, why = model.create(spec)
    if not body then return nil, why end
    local ok
    ok, why = space(body, body.state.position, body.state.joints)
    if not ok then return nil, why end
    next_id = next_id + 1
    local id = "b" .. next_id
    storage:set_int("next_id", next_id)
    ok, why = persist(id, body)
    if not ok then return nil, why end
    occupied = occupied + 1
    activate(id, body)
    log("body_deployed", {id = id})
    return id
end

function M.get(id) return bodies[id] end

function M.intersects(area)
    for _, body in pairs(bodies) do
        for _, other in pairs(body.bounds) do
            if rig.overlap(area, other) then return true end
        end
    end
    return false
end

function M.catalog(project)
    local ids = {}
    for _, id in ipairs(values.keys(bodies)) do
        if not project or bodies[id].spec.project == project then ids[#ids + 1] = id end
    end
    return ids
end

function M.remove(body)
    local key = prefix .. body.id
    if not pcall(storage.set_string, storage, key, "") or storage:get_string(key) ~= "" then
        return nil, "checkpoint_write_failed"
    end
    bodies[body.id] = nil
    occupied = occupied - 1
    log("body_removed", {id = body.id})
    return true
end

function M.pause(body, message)
    body.running = false
    set_epoch(body)
    body.message = message or "Paused"
    return true
end

function M.start(body)
    if body.spec.driver == "manual" then return nil, "manual_driver_requires_apply" end
    if body.proposal then return nil, "review_pending" end
    if body.running then return true end
    set_epoch(body)
    body.running = true
    body.message = "Running"
    return true
end

function M.configure(body, driver, channel, program)
    local spec = values.copy(body.spec)
    spec.driver, spec.channel, spec.program = driver, channel, program
    local replacement, why = model.create(spec)
    if not replacement then return nil, why end
    return replace(body, replacement)
end

function M.reset(body)
    local replacement = assert(model.create(body.spec))
    return replace(body, replacement)
end

local function proposal_body(body, proposal)
    if not values.fields(proposal, {blueprint = true, mobile = true, program = true}) or not next(proposal) then
        return nil, "invalid_proposal"
    end
    local spec = values.copy(body.spec)
    if proposal.blueprint ~= nil then spec.blueprint = proposal.blueprint end
    if proposal.mobile ~= nil then spec.mobile = proposal.mobile end
    if proposal.program ~= nil then spec.driver, spec.program = "vm", proposal.program end
    return model.create(spec)
end

function M.stage(body, proposal)
    local candidate, why = proposal_body(body, proposal)
    if not candidate then return nil, why end
    local clean = {}
    if proposal.blueprint ~= nil then clean.blueprint = candidate.spec.blueprint end
    if proposal.mobile ~= nil then clean.mobile = candidate.spec.mobile end
    if proposal.program ~= nil then clean.program = candidate.spec.program end
    body.proposal = clean
    return M.pause(body, "Proposal ready for review")
end

function M.accept(body)
    if not body.proposal then return nil, "no_proposal" end
    local replacement, why = proposal_body(body, body.proposal)
    if not replacement then return nil, why end
    return replace(body, replacement)
end

function M.dismiss(body)
    body.proposal = nil
    return M.pause(body, "Proposal discarded")
end

local function observe(body)
    return model.observe(body, function(position, joints) return space(body, position, joints) end)
end

local function transition_space(body, target, joints)
    local state, steps = body.state, 1
    local origin = state.position
    steps = math.max(steps, math.ceil(8 * math.max(math.abs(target.x - origin.x), math.abs(target.z - origin.z))))
    for port, value in pairs(joints) do
        steps = math.max(steps, math.ceil(6 * math.abs(value - state.joints[port])))
    end
    for step = 1, steps do
        local ratio = step / steps
        local position = {
            x = origin.x + (target.x - origin.x) * ratio, y = target.y,
            z = origin.z + (target.z - origin.z) * ratio,
        }
        local interpolated = {}
        for port, value in pairs(joints) do
            interpolated[port] = state.joints[port] + (value - state.joints[port]) * ratio
        end
        local ok, why = space(body, position, interpolated)
        if not ok then return nil, why end
    end
    return true
end

local function advance(body, actions, observation)
    if not in_loaded_map(body) then return nil, "unloaded" end
    observation = observation or observe(body)
    local state, applied = model.next(body, observation, actions, function(position, joints)
        return transition_space(body, position, joints)
    end)
    if not state then return nil, applied end
    local ok, why = persist(body.id, body, state)
    if not ok then return nil, why end
    body.state = state
    body.bounds = bounds(body, state.position, state.joints)
    body.frame = nil
    body.message = state.blocked and "Action blocked" or "Tick completed"
    body.trace[#body.trace + 1] = {
        tick = state.tick, observation = {position = observation.position, sensors = observation.sensors},
        actions = applied, position = state.position, blocked = state.blocked,
    }
    if #body.trace > 16 then table.remove(body.trace, 1) end
    return true
end

function M.step(body, actions)
    if body.proposal then return nil, "review_pending" end
    if body.running or body.spec.driver == "external" then return nil, "pause_or_change_driver" end
    return advance(body, actions)
end

function M.run_local()
    for _, id in ipairs(M.catalog()) do
        local body = bodies[id]
        if body.running and body.spec.driver == "vm" then
            local ok, why = advance(body)
            if not ok then
                if why == "unloaded" then body.message = "Waiting for loaded space"
                else M.pause(body, why) end
            end
        end
    end
end

function M.frames()
    local frames = {}
    for id, body in pairs(bodies) do
        if body.running and body.spec.driver == "external" and in_loaded_map(body) then
            if not body.frame then body.frame = observe(body) end
            frames[id] = {
                generation = body.generation, tick = body.state.tick, channel = body.spec.channel,
                name = body.spec.name, project = body.spec.project, source = body.spec.source,
                observation = body.frame, sensors = body.rig.sensors, actuators = body.rig.actuators,
            }
        elseif body.frame then
            set_epoch(body)
        end
    end
    return frames
end

function M.deliver(id, reply)
    local body = bodies[id]
    if not body or not body.running or not body.frame or body.spec.driver ~= "external"
        or type(reply) ~= "table" or reply.generation ~= body.generation or reply.tick ~= body.state.tick then
        return
    end
    local ok, why
    if reply.kind == "actions" then
        ok, why = advance(body, reply.value, body.frame)
    elseif reply.kind == "proposal" then
        ok, why = M.stage(body, reply.value)
    else
        why = "invalid_external_reply"
    end
    if not ok then
        set_epoch(body)
        body.message = why
    end
end

function M.observe(body) return observe(body) end

function M.view(body)
    return values.copy({
        id = body.id, generation = body.generation, running = body.running, message = body.message,
        spec = body.spec, state = body.state, trace = body.trace, proposal = body.proposal,
        sensors = body.rig.sensors, actuators = body.rig.actuators,
        pose = rig.pose(body.rig, body.state.position, body.state.joints),
    })
end

return M
