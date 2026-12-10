-- Stage 00 regression harness retained in S01. No external services, no HTTP, no world-mod dependencies.
local mt = minetest
local diagnostics=dofile(mt.get_modpath(mt.get_current_modname()).."/diagnostics.lua")
local diagnostic_session=diagnostics.new()
lab_diagnostics={record=diagnostic_session.record,snapshot=diagnostic_session.snapshot}
local BUILD = "LAB-003"
local storage = mt.get_mod_storage()
local boot = storage:get_int("boot_count") + 1
local previous_clicks = storage:get_int("click_count")
local session = tostring(os.time()) .. "-" .. tostring(boot) .. "-" .. tostring(mt.get_us_time())
local sequence = 0
local checks = {}
local open_forms = {}
local ticks, total_dt, max_dt = 0, 0, 0

local function emit(event, data)
    sequence = sequence + 1
    data = data or {}
    data.event = event
    data.build = BUILD
    data.session = session
    data.seq = sequence
    mt.log("action", "[IDE-LAB] " .. mt.write_json(data))
    if data.stage then diagnostic_session.record(data) end
end

local function check(name, passed, detail)
    checks[name] = passed == true
    emit("check", {id = name, status = passed and "PASS" or "FAIL", detail = detail or ""})
end

local required = {"mods_loaded", "storage_roundtrip", "player_join", "timer",
                  "station_ready", "rightclick", "form_submit", "counter_write"}
local function summary()
    local passed, failed, missing = 0, {}, {}
    for _, name in ipairs(required) do
        if checks[name] == true then passed = passed + 1
        elseif checks[name] == false then failed[#failed+1] = name
        else missing[#missing+1] = name end
    end
    return {passed = passed, required = #required, failed = failed, missing = missing,
        status = passed == #required and "PASS" or (#failed > 0 and "FAIL" or "INCOMPLETE"),
        ticks = ticks, simulated_seconds = total_dt, max_step_seconds = max_dt,
        boot_count = boot, click_count = storage:get_int("click_count")}
end

storage:set_int("boot_count", boot)
emit("boot", {engine = mt.get_version().string, boot_count = boot,
    previous_click_count = previous_clicks, mapgen = mt.get_mapgen_setting("mg_name")})
check("storage_roundtrip", storage:get_int("boot_count") == boot)

mt.register_node("lab_foundation:ground", {
    description = "Laboratory ground",
    tiles = {"[fill:16x16:#66737D"},
    groups = {cracky = 1, oddly_breakable_by_hand = 1},
})
mt.register_node("lab_foundation:water", {
    description = "Laboratory water placeholder",
    tiles = {"[fill:16x16:#345C91"},
    groups = {cracky = 1},
})
mt.register_alias("mapgen_stone", "lab_foundation:ground")
mt.register_alias("mapgen_water_source", "lab_foundation:water")
mt.register_alias("mapgen_river_water_source", "lab_foundation:water")

local function increment(key)
    local next_count=storage:get_int(key)+1
    storage:set_int(key,next_count)
    return storage:get_int(key)==next_count,next_count
end
local FORM = "lab_foundation:station:"
local function show_station(player, pos)
    local name = player:get_player_name()
    -- Unique form ID prevents a stale submission from being credited.
    local id = FORM .. session .. ":" .. tostring(sequence + 1)
    open_forms[name] = {id = id, pos = vector.new(pos)}
    check("rightclick", true, mt.pos_to_string(pos))
    mt.show_formspec(name, id,
        "formspec_version[4]size[10,5]" ..
        "label[0.5,0.5;Luanti IDE Lab | Stage 00]" ..
        "label[0.5,1.2;The server received your right-click.]" ..
        "label[0.5,1.9;Saved clicks: " .. storage:get_int("click_count") .. "]" ..
        "button[0.5,3;5,0.9;probe;Run interaction test]" ..
        "button_exit[6,3;3,0.9;close;Close]")
end

mt.register_node("lab_foundation:station", {
    description = "Stage 00 diagnostic station",
    tiles = {"[fill:16x16:#26C7D3^[fill:8x8:4,4:#174C58"},
    groups = {cracky = 1, oddly_breakable_by_hand = 1},
    light_source = 5,
    on_rightclick = function(pos, node, player, itemstack)
        if player and player:is_player() then show_station(player, pos) end
        return itemstack
    end,
})

mt.register_on_player_receive_fields(function(player, formname, fields)
    if formname:sub(1, #FORM) ~= FORM then return false end
    local name = player:get_player_name()
    local active = open_forms[name]
    if not active or active.id ~= formname then return true end
    if fields.quit then open_forms[name] = nil; return true end
    if fields.probe then
        local pos = player:get_pos()
        local node = mt.get_node_or_nil(active.pos)
        if not node or node.name ~= "lab_foundation:station" or
                vector.distance(pos, active.pos) > 8 then
            open_forms[name] = nil
            mt.close_formspec(name, formname)
            mt.chat_send_player(name, "Station is unavailable. Right-click it again.")
            return true
        end
        -- Consume this form's probe once. A second deliberate right-click may run another.
        open_forms[name] = nil
        check("form_submit", true)
        local ok,next_count=increment("click_count")
        check("counter_write",ok,
            "saved clicks=" .. next_count)
        mt.close_formspec(name, formname)
        mt.chat_send_player(name, "Interaction recorded. Run /labtest report, then exit normally.")
        emit("interaction_result", summary())
    end
    return true
end)

mt.register_on_mods_loaded(function()
    check("mods_loaded", mt.registered_nodes["lab_foundation:station"] ~= nil)
    mt.after(1, function()
        check("timer", true, "one-second scheduled callback")
    end)
end)

mt.register_globalstep(function(dt)
    ticks = ticks + 1
    total_dt = total_dt + dt
    max_dt = math.max(max_dt, dt)
end)

mt.register_on_joinplayer(function(player)
    check("player_join", true)
    mt.chat_send_player(player:get_player_name(),
        "IDE Lab: automatic tests will run after terrain loads. Follow the interface prompt.")
end)

mt.register_on_leaveplayer(function(player)
    open_forms[player:get_player_name()] = nil
    emit("player_leave")
end)

mt.register_chatcommand("labtest", {
    description = "Stage 00 test station; /labtest report for summary",
    params = "[report]",
    func = function(name, param)
        if param == "report" then
            local s = summary()
            emit("report", s)
            return true, "Stage 00: " .. s.status .. " (" .. s.passed .. "/" .. s.required ..
                "). Exit normally and send the debug log."
        end
        if param ~= "" then return false, "Use /labtest or /labtest report" end
        -- The test game is local-only; no test placement on public servers.
        if not mt.is_singleplayer() then return false, "Use a local singleplayer test world." end
        local player = mt.get_player_by_name(name)
        if not player then return false, "Player not available" end
        local p = player:get_pos()
        local dir = player:get_look_dir()
        local horizontal = math.sqrt(dir.x * dir.x + dir.z * dir.z)
        if horizontal < 0.15 then return false, "Look horizontally and try /labtest again." end
        local pos = vector.round({x = p.x + 3 * dir.x / horizontal, y = p.y + 1,
                                  z = p.z + 3 * dir.z / horizontal})
        local node = mt.get_node_or_nil(pos)
        if not node or (node.name ~= "air" and node.name ~= "lab_foundation:station") then
            emit("station_retry", {position = mt.pos_to_string(pos), node = node and node.name or "unloaded"})
            return false, "Look toward clear space, wait for terrain, and try /labtest again."
        end
        if mt.is_protected(pos, name) then return false, "Test position is protected" end
        if node.name == "air" then mt.set_node(pos, {name = "lab_foundation:station"}) end
        check("station_ready", mt.get_node(pos).name == "lab_foundation:station", mt.pos_to_string(pos))
        return true, "Right-click the cyan block ahead at " .. mt.pos_to_string(pos) ..
            ", then press Run interaction test."
    end,
})

mt.register_on_shutdown(function()
    emit("shutdown", summary())
end)


-- S00 automatic regression uses an isolated counter key and temporary station.
-- Actual UI reachability remains human evidence, not a simulated success.
local auto_done=false
local function foundation_auto(name,attempt)
    local player=mt.get_player_by_name(name)
    if not player then return end
    local p=vector.round(player:get_pos())
    local pos={x=p.x,y=p.y+2,z=p.z+3}
    local node=mt.get_node_or_nil(pos)
    if not node or node.name~="air" or mt.is_protected(pos,name) then
        if attempt<10 then mt.after(1,foundation_auto,name,attempt+1); return end
        emit("auto_regression",{stage="S00",status="INCOMPLETE",reason="no clear loaded fixture position"})
        return
    end
    mt.set_node(pos,{name="lab_foundation:station"})
    local placed=mt.get_node(pos).name=="lab_foundation:station"
    if placed then mt.remove_node(pos) end
    local cleaned=mt.get_node(pos).name=="air"
    local counter_ok=increment("auto_counter")
    local s=summary()
    local core=checks.mods_loaded and checks.storage_roundtrip and checks.player_join and checks.timer
    emit("auto_regression",{stage="S00",status=core and placed and cleaned and counter_ok and "PASS" or "FAIL",
        mods_loaded=checks.mods_loaded,storage_roundtrip=checks.storage_roundtrip,
        player_join=checks.player_join,timer=checks.timer,station_ready=placed,
        counter_write=counter_ok,fixture_cleanup=cleaned,
        manual_rightclick="not simulated",manual_form_submit="not simulated",
        ticks=s.ticks})
end
mt.register_on_joinplayer(function(player)
    if auto_done or not mt.is_singleplayer() then return end
    auto_done=true
    mt.after(1.5,foundation_auto,player:get_player_name(),1)
end)
