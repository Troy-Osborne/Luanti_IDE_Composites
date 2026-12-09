local mt, values, rig, world, transport, render, topology, examples = ...
local forms, serial = {}, 0
local esc = mt.formspec_escape
local panels = {"Run", "Controller", "Review", "Contract", "Trace"}

local function player_allowed(name)
    return mt.is_singleplayer() and mt.get_player_by_name(name) ~= nil
end

local function json(value)
    return mt.write_json(value, true) or ""
end

local function button(x, y, width, name, label)
    return ("button[%g,%g;%g,0.75;%s;%s]"):format(x, y, width, name, label)
end

local function area(x, y, w, h, name, title, value)
    return ("textarea[%g,%g;%g,%g;%s;%s;%s]"):format(x, y, w, h, name, esc(title), esc(value))
end

local function field(x, y, w, name, title, value)
    return ("field[%g,%g;%g,0.75;%s;%s;%s]field_close_on_enter[%s;false]"):format(
        x, y, w, name, esc(title), esc(value), name)
end

local function parse_object(text)
    if type(text) ~= "string" or #text > 32768 or not text:match("^%s*{") then
        return nil, "Enter a JSON object up to 32 KiB."
    end
    local ok, value = pcall(mt.parse_json, text)
    if not ok or type(value) ~= "table" then return nil, "Invalid JSON object." end
    return value
end

local function visible_bodies(name, project)
    local ids = {}
    for _, id in ipairs(world.catalog(project)) do
        if world.get(id).spec.owner == name then ids[#ids + 1] = id end
    end
    return ids
end

local function pretty_status(text)
    return tostring(text or "Request rejected"):gsub("_", " ")
end

local function default_output(body)
    for _, port in ipairs(values.keys(body.rig.actuators)) do
        if port:sub(1, 6) == "joint." then return port end
    end
    return values.keys(body.rig.actuators)[1]
end

local function run_panel(body)
    local s = body.state
    local position = ("%g, %g, %g"):format(s.position.x, s.position.y, s.position.z)
    local controls = body.running and button(4.3, 5.45, 2.1, "pause", "Pause")
        or (body.spec.driver ~= "manual" and button(4.3, 5.45, 2.1, "start", "Run") or "")
    local extra = ""
    if body.spec.driver == "manual" then
        local output = default_output(body)
        local sample = output and json({[output] = 0.5}) or "{}"
        extra = area(4.3, 6.65, 7.5, 2.5, "actions", "Manual actuator signals", sample)
            .. button(12.1, 7.1, 3, "act", "Apply one tick")
    elseif body.spec.driver == "vm" then
        extra = button(12.1, 5.45, 3, "step", "Step VM")
    else
        extra = area(4.3, 6.7, 10.8, 1.8, "", "External controller", transport.status()
            .. "\nChannel " .. body.spec.channel .. ". Run makes this body visible to the adapter.")
    end
    return area(4.3, 2.25, 10.8, 2.95, "", body.id .. "  " .. body.spec.name,
        ("Driver  %s\nTick  %d\nOrigin  %s\nParts  %d    Moving joints  %d\n%s"):format(
            body.spec.driver, s.tick, position, #body.rig.parts, #body.rig.moving, body.message))
        .. controls .. button(7, 5.45, 2.5, "reset", "Reset episode") .. extra
end

local function controller_panel(body, editor)
    local text = editor or (body.spec.program and json(body.spec.program) or "")
    return area(4.3, 2.25, 10.8, 4.25, "program", "Register or LIF controller JSON", text)
        .. button(4.3, 6.7, 2.7, "vm_example", "VM example")
        .. button(7.1, 6.7, 2.7, "lif_example", "LIF example")
        .. button(10, 6.7, 5.1, "install_vm", "Install controller")
        .. field(4.3, 7.8, 4.3, "book", "Project code book ID", "")
        .. button(8.8, 7.8, 3.5, "load_book", "Load code book")
        .. field(4.3, 8.85, 4.3, "channel", "External channel", body.spec.channel or "nsr")
        .. button(8.8, 8.85, 3.5, "install_external", "Use external")
        .. button(12.5, 8.85, 2.6, "install_manual", "Use manual")
end

local function review_panel(body, editor)
    if body.proposal then
        return area(4.3, 2.25, 10.8, 5.8, "", "Pending blueprint or controller proposal", json(body.proposal))
            .. button(4.3, 8.3, 4.2, "accept", "Apply and reset")
            .. button(8.75, 8.3, 3.2, "dismiss", "Discard")
    end
    return area(4.3, 2.25, 10.8, 5.8, "proposal", "Proposal JSON", editor or "")
        .. button(4.3, 8.3, 5, "stage", "Stage for review")
end

local function contract_panel(body)
    local lines = {"Sensor inputs"}
    for _, name in ipairs(values.keys(body.rig.sensors)) do
        lines[#lines + 1] = name .. "  " .. body.rig.sensors[name]
    end
    lines[#lines + 1] = "\nActuator outputs"
    for _, name in ipairs(values.keys(body.rig.actuators)) do
        lines[#lines + 1] = name .. "  " .. body.rig.actuators[name]
    end
    return area(4.3, 2.25, 5.1, 6.85, "", "Signals in [-1, 1]", table.concat(lines, "\n"))
        .. area(9.65, 2.25, 5.45, 6.85, "", "Blueprint JSON", json(body.spec.blueprint))
end

local function trace_panel(body)
    local checkpoint = {
        version = 1, body_id = body.id, state = body.state, trace = body.trace,
    }
    return area(4.3, 2.25, 10.8, 6.85, "", "Checkpoint and last 16 ticks", json(checkpoint))
end

local panel_renderers = {run_panel, controller_panel, review_panel, contract_panel, trace_panel}
local panel_help = {
    "Run or step the body. Reset returns to its deployment position and clears controller memory.",
    "Installing a controller resets the episode. Load an example or paste a descriptor generated by your application.",
    "Stage a blueprint or controller for inspection. Apply installs it and resets the episode at the deployment position.",
    "Use these names for controller ports. Copy the blueprint to share its anatomy with an adapter.",
    "The current checkpoint survives restart. Recent observations and actions are kept for this session.",
}

local function show(name, context, selected, panel, message, editor)
    if not player_allowed(name) then return false end
    context, panel = context or {}, panel or 1
    local ids = visible_bodies(name, context.project)
    local labels, index = {}, 1
    for i, id in ipairs(ids) do
        labels[i] = esc(id .. "  " .. world.get(id).spec.name)
        if id == selected then index = i end
    end
    local id = ids[index]
    local body = id and world.get(id)
    serial = serial + 1
    local form = "lab_embodiment:" .. serial
    forms[name] = {
        form = form, ids = ids, id = id, generation = body and body.generation,
        panel = panel, context = context,
    }
    local fs = "formspec_version[4]size[15.6,11.9]bgcolor[#162333F5;false]label[0.4,0.42;Composite runtime]"
        .. "textlist[0.4,1.35;3.5,6.1;bodies;" .. table.concat(labels, ",") .. ";" .. index .. ";false]"
        .. button(0.4, 7.7, 3.5, "demo", "Deploy demo")
        .. button(0.4, 8.65, 3.5, "refresh", "Refresh")
    if body then
        fs = fs .. "tabheader[4.2,1.35;panel;" .. table.concat(panels, ",") .. ";" .. panel .. ";false;false]"
            .. panel_renderers[panel](body, editor)
            .. button(0.4, 9.6, 3.5, "remove", "Remove body")
    else
        fs = fs .. area(4.3, 2.25, 10.8, 4, "", "No deployed bodies",
            "Deploy the demo, a constructor draft, or a Machine workshop design.")
    end
    local status = message or (body and panel_help[panel])
    if status then fs = fs .. area(4.3, 10.02, 10.8, 0.9, "", "", status) end
    fs = fs .. button(4.3, 11.03, 2.6, "desktop", "Desktop")
        .. "button_exit[12.1,11.03;3,0.75;close;Close]"
    mt.show_formspec(name, form, fs)
    return true
end

local function active_project(project)
    return project or values.keys(lab_desktop.snapshot().projects)[1] or "default"
end

local function show_deploy(name, context, message, label, mobile)
    if not player_allowed(name) then return false end
    serial = serial + 1
    local form = "lab_embodiment:" .. serial
    forms[name] = {form = form, deploy = true, context = context, mobile = mobile}
    local source = context.design and ("Workshop design " .. context.design)
        or ("Draft " .. context.draft_key .. " · revision " .. context.revision)
    mt.show_formspec(name, form, "formspec_version[4]size[9,5.4]bgcolor[#162333F5;false]label[0.4,0.4;Deploy a composite body]"
        .. field(0.4, 1.45, 8.1, "label", "Body name", label or "Composite")
        .. "checkbox[0.45,2.36;mobile;Expose movement actuators;" .. tostring(mobile == true) .. "]"
        .. area(0.4, 3.05, 8.1, 1.05, "", source,
            message or "Choose a clear area. The runtime saves a copy of the design.")
        .. button(0.4, 4.35, 3.5, "deploy", "Deploy near me")
        .. "button_exit[6,4.35;2.5,0.75;close;Close]")
    return true
end

local function add_nearby(name, project, source, title, blueprint, mobile, program)
    local compiled, why = rig.compile(blueprint, mobile)
    if not compiled then return nil, why end
    local player = mt.get_player_by_name(name)
    local pos = vector.round(player:get_pos())
    local y = player:get_pos().y + 1 - rig.bottom(compiled)
    local dir = player:get_look_dir()
    local signs = {{dir.x * 5, dir.z * 5}, {5, 0}, {0, 5}, {-5, 0}, {0, -5}, {5, 5}, {-5, -5}}
    local spec = {
        name = title, owner = name, project = project, source = source, blueprint = blueprint, mobile = mobile,
        driver = program and "vm" or "manual", program = program,
    }
    for _, d in ipairs(signs) do
        if math.abs(d[1]) + math.abs(d[2]) >= 2 then
            spec.home = {x = math.floor(pos.x + d[1] + 0.5), y = y, z = math.floor(pos.z + d[2] + 0.5)}
            local id, why = world.add(spec)
            if id then return id end
            if why ~= "terrain_blocked" and why ~= "body_blocked" and why ~= "unloaded" then return nil, why end
        end
    end
    return nil, "Move to an open area and try again."
end

local function dispatch(body, f)
    if f.start then
        if body.spec.driver == "external" and not transport.enabled() then return nil, transport.status() end
        return world.start(body)
    elseif f.pause then
        return world.pause(body)
    elseif f.reset then
        return world.reset(body)
    elseif f.step and body.spec.driver == "vm" then
        return world.step(body)
    elseif f.act and body.spec.driver == "manual" then
        local actions, why = parse_object(f.actions)
        if not actions then return nil, why end
        return world.step(body, actions)
    elseif f.install_manual then
        return world.configure(body, "manual")
    elseif f.install_external then
        return world.configure(body, "external", f.channel)
    elseif f.install_vm then
        local program, why = parse_object(f.program)
        if not program then return nil, why end
        return world.configure(body, "vm", nil, program)
    elseif f.stage and not body.proposal then
        local proposal, why = parse_object(f.proposal)
        if not proposal then return nil, why end
        return world.stage(body, proposal)
    elseif f.accept then
        return world.accept(body)
    elseif f.dismiss then
        return world.dismiss(body)
    end
end

lab_constructor.register_deployer(function(name, context)
    return show_deploy(name, context)
end)

lab_machines.register_embodiment(function(name, context)
    local design = lab_machines.design(context.design)
    if not design then return false end
    context.project = active_project(context.project)
    return show_deploy(name, context, nil, #design.title <= 64 and design.title or nil)
end, world.intersects)

lab_desktop.register("embodiment", "Composite runtime", "Deploy bodies and run local or external controllers.", function(name, context)
    return show(name, context)
end)

mt.register_chatcommand("bodies", {
    description = "Open composite runtime",
    params = "[body ID]",
    func = function(name, id)
        if not player_allowed(name) then return false, "Available in a local world." end
        return show(name, nil, id)
    end,
})

render.on_select(function(name, id)
    local body = world.get(id)
    if body and body.spec.owner == name then show(name, {project = body.spec.project}, id) end
end)

mt.register_on_player_receive_fields(function(player, form, f)
    if form:sub(1, 15) ~= "lab_embodiment:" then return false end
    local name = player:get_player_name()
    local state = forms[name]
    if not state or state.form ~= form or not player_allowed(name) then return true end
    if f.quit then forms[name] = nil; return true end
    local context = state.context
    if state.deploy then
        if f.mobile ~= nil then state.mobile = f.mobile == "true" end
        if not f.deploy then return true end
        local source = context.design or context.draft_key
        local design, why
        if context.design then
            design = lab_machines.design(context.design)
            if not design then why = "Saved design unavailable." end
        else
            design, why = lab_constructor.snapshot(source)
            if design and design.revision ~= context.revision then
                design, why = nil, "Draft changed. Reopen it in the constructor."
            end
        end
        local id
        if design then
            id, why = add_nearby(name, context.project, source, f.label, design.blueprint, state.mobile == true)
        end
        if id then show(name, {project = context.project}, id, 1, "Body deployed.")
        else show_deploy(name, context, pretty_status(why), type(f.label) == "string" and f.label:sub(1, 64) or nil, state.mobile) end
        return true
    end
    local id, panel = state.id, state.panel
    local body = id and world.get(id)
    if f.desktop then
        forms[name] = nil
        mt.close_formspec(name, form)
        lab_desktop.open(name)
    elseif f.bodies then
        local event = mt.explode_textlist_event(f.bodies)
        if event.index and state.ids[event.index] then show(name, context, state.ids[event.index], panel) end
    elseif f.panel then
        local index = tonumber(f.panel)
        if values.integer(index, 1, #panels) then show(name, context, id, index) end
    elseif f.demo then
        local project = active_project(context.project)
        local demo, why = add_nearby(name, project, "example", "Hinged explorer", topology.example(),
            true, examples.program("lif", "joint.motor"))
        show(name, context, demo or id, 1, demo and "Demo deployed. Run to start its spiking controller." or pretty_status(why))
    elseif f.refresh or not body then
        show(name, context, id, panel)
    elseif body.generation ~= state.generation then
        show(name, context, id, panel, "Body changed. Review the current state.")
    elseif f.load_book then
        local book = lab_desktop.snapshot().resources[f.book]
        if book and book.kind == "code" and book.project == body.spec.project then
            show(name, context, id, 2, "Review the code book, then install it.", book.value)
        else
            show(name, context, id, 2, "Enter the ID of a code book in this body's project.",
                type(f.program) == "string" and #f.program <= 32768 and f.program or nil)
        end
    elseif f.vm_example or f.lif_example then
        local kind = f.lif_example and "lif" or "register"
        show(name, context, id, 2, "Review or edit the example, then install it.", json(examples.program(kind, default_output(body))))
    elseif f.remove then
        local confirm = "formspec_version[4]size[8,3.2]label[0.4,0.5;"
            .. esc("Remove " .. body.id .. "  " .. body.spec.name .. "?") .. "]"
            .. button(0.4, 1.75, 3.1, "confirm_remove", "Remove body")
            .. button(4.4, 1.75, 3.1, "refresh", "Cancel")
        mt.show_formspec(name, form, confirm)
        state.confirm_remove = true
    elseif f.confirm_remove and state.confirm_remove then
        local removed, why = world.remove(body)
        show(name, context, id, 1, removed and "Body removed." or pretty_status(why))
    else
        local ok, why = dispatch(body, f)
        if ok or why then
            local edited = not ok and (f.install_vm and f.program or f.stage and f.proposal) or nil
            if type(edited) ~= "string" or #edited > 32768 then edited = nil end
            local message
            if not ok then message = pretty_status(why)
            elseif f.install_vm or f.install_external or f.install_manual then
                message = "Controller saved. Open Run to control the body."
            elseif f.accept then
                message = "Proposal applied. The episode is paused at the deployment position."
            end
            show(name, context, id, panel, message, edited)
        end
    end
    return true
end)

mt.register_on_leaveplayer(function(player)
    local name = player:get_player_name()
    forms[name] = nil
    for _, id in ipairs(visible_bodies(name)) do
        local body = world.get(id)
        if body.running then world.pause(body) end
    end
end)
