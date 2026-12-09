-- The optional relay is polled asynchronously. One outstanding exchange per world.
local mt, values, session, http, log = ...
local port = tonumber(mt.settings:get("luanti_ide.port")) or 8765
local token = mt.settings:get("luanti_ide.token") or ""
local ready = http and values.integer(port, 1, 65535) and #token >= 16 and token:match("^[A-Za-z0-9]+$")
local status = ready and "Relay ready" or "Relay disabled or unconfigured"
local pending, advertised, retry_at = false, false, 0
local M = {}

local function update_status(message)
    if status == message then return end
    status = message
    log("relay_status", {status = status})
end

function M.status() return status end
function M.enabled() return not not ready end

function M.poll(frames, deliver)
    local now = mt.get_us_time()
    if not ready or pending or now < retry_at then return end
    local active = next(frames) ~= nil
    if not active and not advertised then return end
    local encoded = mt.write_json({session = session, frames = frames})
    if not encoded then
        update_status("Frame encoding failed")
        retry_at = now + 2000000
        return
    end
    pending = true
    advertised = advertised or active
    local sent = pcall(http.fetch, {
        url = "http://127.0.0.1:" .. port .. "/v1/embodiment/exchange",
        method = "POST", timeout = 2, data = encoded,
        extra_headers = {"Content-Type: application/json", "Authorization: Bearer " .. token},
    }, function(response)
        pending = false
        if response.succeeded and response.code == 200 and type(response.data) == "string" and #response.data <= 262144 then
            local ok, packet = pcall(mt.parse_json, response.data)
            if ok and type(packet) == "table" and packet.ok == true and type(packet.result) == "table"
                and type(packet.result.replies) == "table" then
                advertised = active
                update_status("Relay connected")
                for _, id in ipairs(values.keys(packet.result.replies)) do
                    if frames[id] then deliver(id, packet.result.replies[id]) end
                end
                return
            end
        end
        update_status("Relay unavailable (HTTP " .. tostring(response.code or 0) .. ")")
        retry_at = mt.get_us_time() + 2000000
    end)
    if not sent then
        pending = false
        update_status("Relay request failed")
        retry_at = now + 2000000
    end
end

return M
