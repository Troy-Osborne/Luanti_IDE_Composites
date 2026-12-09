local mt, rig, world = ...
local M, views = {}, {}
local select_body
local entity = "lab_embodiment:part"

local function texture(color)
    local side = "[fill:16x16:" .. color
    return {side, side, side, side, side, side}
end

local palettes = {
    core = texture("#507ED1"), frame = texture("#6CB2A8"), armor = texture("#D8DEE7"),
    wheel = texture("#303942"), cab = texture("#4CA5BA"),
    actuator = texture("#D7A748"), tool = texture("#B47744"),
}

mt.register_entity(entity, {
    initial_properties = {
        visual = "cube", textures = palettes.frame, glow = 2, static_save = false,
        physical = false, collide_with_objects = false, pointable = true,
    },
    on_activate = function(self)
        self.object:set_armor_groups({immortal = 1})
    end,
    on_rightclick = function(self, player)
        if select_body and self.body_id and player and player:is_player() then
            select_body(player:get_player_name(), self.body_id)
        end
    end,
})

function M.on_select(callback) select_body = callback end

local function visible(body, players)
    for _, player in ipairs(players) do
        if player:get_player_name() == body.spec.owner and vector.distance(player:get_pos(), body.state.position) < 48 then
            return true
        end
    end
    return false
end

local function clear(id)
    if not views[id] then return end
    for _, object in pairs(views[id].parts) do
        if object:get_pos() then object:remove() end
    end
    views[id] = nil
end

function M.update()
    local players = mt.get_connected_players()
    for id in pairs(views) do
        local body = world.get(id)
        if not body or not visible(body, players) then clear(id) end
    end
    for _, id in ipairs(world.catalog()) do
        local body = world.get(id)
        if visible(body, players) then
            local view = views[id] or {parts = {}}
            views[id] = view
            if view.rig ~= body.rig then
                clear(id)
                view = {parts = {}, rig = body.rig}
                views[id] = view
            end
            local pose = rig.pose(body.rig, body.state.position, body.state.joints)
            for _, part in ipairs(body.rig.parts) do
                local p = pose[part]
                local position = p.position
                local object = view.parts[part]
                if not object or not object:get_pos() then
                    local node = mt.get_node_or_nil(vector.round(position))
                    if node and node.name ~= "ignore" then
                        object = mt.add_entity(position, entity)
                        if object then
                            view.parts[part] = object
                            local is_core = part == body.rig.blueprint.core
                            object:get_luaentity().body_id = id
                            local x, y, z = p.size.x / 2, p.size.y / 2, p.size.z / 2
                            object:set_properties({
                                visual_size = p.size, selectionbox = {-x, -y, -z, x, y, z},
                                textures = is_core and palettes.core or palettes[p.role],
                                nametag = is_core and (id .. " " .. body.spec.name) or part,
                                nametag_color = "#FFFFFF",
                            })
                        end
                    end
                end
                if object and object:get_pos() then
                    local old = object:get_pos()
                    if old.x ~= position.x or old.y ~= position.y or old.z ~= position.z then object:move_to(position, true) end
                    if object:get_yaw() ~= -p.yaw then object:set_yaw(-p.yaw) end
                end
            end
        end
    end
end

return M
