local http = minetest.request_http_api and minetest.request_http_api()
local token = minetest.settings:get("luanti_ide.token") or ""
local port = tonumber(minetest.settings:get("luanti_ide.port")) or 8765
local form = "luanti_ide:workbench"
local state = {}
local escape = minetest.formspec_escape
local local_registry = dofile(minetest.get_modpath(minetest.get_current_modname()) .. '/local_registry.lua')
luanti_ide = {register_capability = local_registry.register}

minetest.register_privilege("luanti_ide_access", {
    description = "Access game IDE and any configured host capabilities",
    give_to_singleplayer = true,
    give_to_admin = false,
})

local function allowed(name)
    return minetest.is_singleplayer() and minetest.check_player_privs(name, {luanti_ide_access = true})
end

local function show(name, s)
    if state[name] ~= s or not minetest.get_player_by_name(name) or not allowed(name) then return end
    minetest.show_formspec(name, form,
        "formspec_version[4]size[13,10]" ..
        "label[0.5,0.4;Luanti IDE | Workbench]" ..
        "field[0.5,1;12,0.8;capability;Capability;" .. escape(s.capability) .. "]" ..
        "textarea[0.5,2;12,2.1;args;JSON arguments;" .. escape(s.args) .. "]" ..
        "button[0.5,4.2;3,0.8;local_discover;Game catalog]" ..
        "button[3.6,4.2;3,0.8;local_invoke;Run in game]" ..
        "button[6.7,4.2;2.8,0.8;discover;Host catalog]" ..
        "button[9.6,4.2;2.8,0.8;invoke;Run on host]" ..
        "textarea[0.5,5.2;12,4.3;result;Result;" .. escape(s.result) .. "]")
end

local function request(name, s, endpoint, data)
    if not http or #token < 16 or port < 1 or port > 65535 or port % 1 ~= 0 then
        s.result = "Bridge unavailable. Check secure.http_mods, port and token."
        show(name, s)
        return
    end
    if s.pending then return end
    s.pending = true
    s.result = "Waiting for host response..."
    show(name, s)
    http.fetch({
        url = "http://127.0.0.1:" .. port .. endpoint,
        method = "POST", timeout = 5,
        data = data,
        extra_headers = {"Content-Type: application/json", "Authorization: Bearer " .. token},
    }, function(res)
        if state[name] ~= s then return end
        s.pending = false
        local decoded = res.data and minetest.parse_json(res.data)
        if type(decoded) == "table" then
            s.result = (minetest.write_json(decoded, true) or "Invalid response"):sub(1, 32768)
        else
            s.result = "Host unavailable or invalid response (HTTP " .. tostring(res.code) .. ")"
        end
        show(name, s)
    end)
end

-- Reusable trusted interaction entry point; a game can call this from its own objects.
local function open_workbench(name, context)
    if not allowed(name) then return false end
    local s = {capability = "math.add", args = '{"a":2,"b":3}',
        result = "Run in game without a host, or use the optional host bridge.",
        context = context or {}}
    state[name] = s
    show(name, s)
    return true
end
luanti_ide.open_workbench = open_workbench

minetest.register_node("luanti_ide:workbench", {
    description = "IDE Workbench (prototype)",
    tiles = {"unknown_node.png^[colorize:#3979C5:120"},
    groups = {cracky = 2, oddly_breakable_by_hand = 2},
    on_rightclick = function(pos, node, player, itemstack)
        if player and player:is_player() then
            open_workbench(player:get_player_name(), {position = vector.new(pos), node = node.name})
        end
        return itemstack
    end,
})

minetest.register_chatcommand("ide", {
    description = "Open the game IDE workbench",
    privs = {luanti_ide_access = true},
    func = function(name)
        open_workbench(name)
    end,
})

minetest.register_on_player_receive_fields(function(player, formname, fields)
    if formname ~= form then return false end
    local name = player:get_player_name()
    local s = state[name]
    if not s or not allowed(name) then return true end
    if fields.quit then state[name] = nil; return true end
    if s.pending then return true end
    s.capability = (fields.capability or s.capability):sub(1, 128)
    s.args = (fields.args or s.args):sub(1, 32768)
    if fields.local_discover then
        s.result = (minetest.write_json({ok = true, result = local_registry.catalog()}, true) or "Invalid result"):sub(1, 32768)
        show(name, s)
    elseif fields.local_invoke then
        local args = minetest.parse_json(s.args)
        if type(args) ~= "table" or not s.args:match("^%s*{") then
            s.result = "Arguments must be a JSON object."
        else
            local result = local_registry.invoke(s.capability, args, {player = name, object = s.context})
            local ok, encoded = pcall(minetest.write_json, result, true)
            s.result = (ok and encoded or "Result is not JSON serializable"):sub(1, 32768)
        end
        show(name, s)
    elseif fields.discover then
        request(name, s, "/v1/capabilities", "{}")
    elseif fields.invoke then
        -- Parse syntax locally; the host validates the object and capability.
        local args = minetest.parse_json(s.args)
        if type(args) ~= "table" or not s.args:match("^%s*{") then
            s.result = "Arguments must be a JSON object."
            show(name, s)
        else
            -- Keep the original JSON object, including empty objects.
            request(name, s, "/v1/invoke", '{"capability":' .. minetest.write_json(s.capability) .. ',"args":' .. s.args .. '}')
        end
    end
    return true
end)

minetest.register_on_leaveplayer(function(player)
    state[player:get_player_name()] = nil
end)


-- Trusted asynchronous capability client shared by spatial applications.
-- A single in-flight request, no implicit retries. No raw URL or token exposure.
local shared_pending=false
function luanti_ide.request_capability(name,mode,cap,args,callback)
    if not allowed(name) or not http or #token<16 or port<1 or port>65535 or port%1~=0 then return nil,"bridge_unavailable" end
    if shared_pending then return nil,"bridge_busy" end
    if mode~="catalog" and mode~="read" and mode~="invoke" then return nil,"invalid_mode" end
    if type(callback)~="function" then return nil,"invalid_callback" end
    local data="{}"
    if mode~="catalog" then
        if type(cap)~="string" or #cap>128 or not cap:match("^[%w_.%-]+$") or type(args)~="string" or #args>16384 or not args:match("^%s*{") then return nil,"invalid_request" end
        local ok,decoded=pcall(minetest.parse_json,args)
        if not ok or type(decoded)~="table" then return nil,"invalid_json" end
        data='{"capability":'..minetest.write_json(cap)..',"args":'..args..'}'
    end
    shared_pending=true
    local endpoint=mode=="catalog" and "/v1/capabilities" or (mode=="read" and "/v1/read" or "/v1/invoke")
    local sent=pcall(http.fetch,{
        url="http://127.0.0.1:"..port..endpoint,method="POST",timeout=3,data=data,
        extra_headers={"Content-Type: application/json","Authorization: Bearer "..token}
    },function(res)
        shared_pending=false
        local response
        if type(res.data)=="string" and #res.data>0 and #res.data<=65536 then
            local ok,v=pcall(minetest.parse_json,res.data)
            if ok and type(v)=="table" and type(v.ok)=="boolean" then response=v end
        end
        if res.succeeded and res.code==200 and response and response.ok then callback("ok",response.result)
        elseif response and response.ok==false then callback("rejected")
        else callback(mode=="invoke" and "uncertain" or "unavailable") end
    end)
    if not sent then shared_pending=false;return nil,"bridge_unavailable" end
    return true
end
function luanti_ide.local_catalog() return local_registry.catalog() end
function luanti_ide.local_call(name,cap,args)
    if not allowed(name) then return nil,"denied" end
    local ok,decoded=pcall(minetest.parse_json,args)
    if not ok or type(decoded)~="table" or not args:match("^%s*{") then return nil,"invalid_json" end
    return local_registry.invoke(cap,decoded,{player=name})
end
