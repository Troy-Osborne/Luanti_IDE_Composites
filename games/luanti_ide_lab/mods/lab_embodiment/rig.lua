-- Adapt constructor blueprints and workshop designs to the same kinematic model.
local values, topology, machines = ...
local M = {stride = 0.5, bounds = machines.bounds, overlap = machines.overlaps}

local function joints_from_root(blueprint)
    local links = {}
    for name in pairs(blueprint.parts) do links[name] = {} end
    for _, joint in ipairs(blueprint.joints) do
        links[joint.a][#links[joint.a] + 1] = {joint = joint, reverse = false}
        links[joint.b][#links[joint.b] + 1] = {joint = joint, reverse = true}
    end

    local seen = {[blueprint.core] = true}
    local queue, tree, signs = {blueprint.core}, {}, {}
    for _, parent in ipairs(queue) do
        for _, link in ipairs(links[parent]) do
            local joint = link.joint
            local reverse = link.reverse
            local child = reverse and joint.a or joint.b
            if not seen[child] then
                seen[child] = true
                queue[#queue + 1] = child
                if reverse then
                    joint = {
                        id = joint.id, kind = joint.kind, a = parent, b = child,
                        anchor_a = joint.anchor_b, anchor_b = joint.anchor_a,
                    }
                end
                tree[#tree + 1] = joint
                if joint.kind ~= "fixed" then signs[joint.id] = reverse and -1 or 1 end
            end
        end
    end
    return tree, signs
end

function M.compile(blueprint, mobile)
    if type(blueprint) ~= "table" or type(blueprint.parts) ~= "table" then
        return nil, "invalid_blueprint"
    end
    local canonical = {version = blueprint.version, core = blueprint.core, parts = {}, joints = {}}
    local source_joints = blueprint.joints
    if source_joints == nil then source_joints = {} end
    if not values.size(source_joints, 64) then return nil, "invalid_joint_list" end
    local count = 0
    for name, part in pairs(blueprint.parts) do
        count = count + 1
        if count > 32 or not values.id(name) or type(part) ~= "table" or not values.vector(part.position, 16)
            or (part.anchors ~= nil and type(part.anchors) ~= "table") then
            return nil, "invalid_part"
        end
        local anchors, anchor_count = {}, 0
        for key, offset in pairs(part.anchors or {}) do
            anchor_count = anchor_count + 1
            if anchor_count > 32 or not values.id(key) or not values.vector(offset, 16) then
                return nil, "invalid_anchor"
            end
            anchors[key] = values.position(offset)
        end
        canonical.parts[name] = {position = values.position(part.position), anchors = anchors, size = part.size, role = part.role}
    end
    for i, joint in ipairs(source_joints) do
        if type(joint) ~= "table" or not values.id(joint.id) or not values.id(joint.a)
            or not values.id(joint.b) or not values.id(joint.anchor_a) or not values.id(joint.anchor_b) then
            return nil, "invalid_joint"
        end
        canonical.joints[i] = {
            id = joint.id, kind = joint.kind, a = joint.a, b = joint.b,
            anchor_a = joint.anchor_a, anchor_b = joint.anchor_b,
        }
    end
    local topology_result, why = topology.compile(canonical)
    if not topology_result then return nil, why end
    if #topology_result.moving ~= #values.keys(topology_result.clusters) - 1 then
        return nil, "moving_joints_must_form_a_tree"
    end

    local tree, signs = joints_from_root(canonical)
    local definition
    definition, why = machines.validate({version = 1, core = canonical.core, parts = canonical.parts, joints = tree})
    if not definition then return nil, why end
    canonical.parts = definition.parts

    local sensors = {
        ["blocked"] = "Previous action was blocked",
        ["probe.east"] = "Clear for one step along +X",
        ["probe.west"] = "Clear for one step along -X",
        ["probe.north"] = "Clear for one step along -Z",
        ["probe.south"] = "Clear for one step along +Z",
    }
    local actuators, moving = {}, {}
    if mobile then
        actuators["drive.x"] = "Move along X by up to half a node"
        actuators["drive.z"] = "Move along Z by up to half a node"
    end
    for _, joint in ipairs(topology_result.moving) do
        local port = "joint." .. joint.id
        sensors[port] = "Current normalized " .. joint.kind .. " position"
        actuators[port] = "Target normalized " .. joint.kind .. " position"
        moving[#moving + 1] = {port = port, id = joint.id, sign = signs[joint.id]}
    end
    return {
        blueprint = canonical, definition = definition, moving = moving,
        parts = values.keys(canonical.parts), sensors = sensors, actuators = actuators,
    }
end

function M.bottom(rig)
    local parts = rig.blueprint.parts
    local relative = parts[rig.blueprint.core].position.y
    local bottom = math.huge
    for _, part in pairs(parts) do
        bottom = math.min(bottom, part.position.y - relative - part.size.y / 2)
    end
    return bottom
end

function M.pose(rig, origin, joints)
    local controls = {}
    for _, joint in ipairs(rig.moving) do
        controls[joint.id] = (joints[joint.port] or 0) * joint.sign
    end
    return assert(machines.pose_validated(rig.definition, origin, 0, controls))
end

return M
