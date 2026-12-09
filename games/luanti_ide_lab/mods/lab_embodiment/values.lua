local M = {}

function M.id(value, limit)
    return type(value) == "string" and #value <= (limit or 64)
        and value:match("^[A-Za-z0-9_][A-Za-z0-9_.%-]*$") ~= nil
end

function M.number(value, min, max)
    return type(value) == "number" and value >= min and value <= max
end

function M.integer(value, min, max)
    return M.number(value, min, max) and value % 1 == 0
end

function M.vector(value, limit)
    return type(value) == "table" and M.number(value.x, -limit, limit)
        and M.number(value.y, -limit, limit) and M.number(value.z, -limit, limit)
end

function M.position(value)
    return {x = value.x, y = value.y, z = value.z}
end

function M.copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, entry in pairs(value) do result[key] = M.copy(entry) end
    return result
end

function M.keys(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

function M.size(list, limit)
    if type(list) ~= "table" or #list > limit then return nil end
    local size = #list
    local count = 0
    for key in pairs(list) do
        if not M.integer(key, 1, size) then return nil end
        count = count + 1
    end
    if count == size then return size end
end

function M.fields(value, fields)
    if type(value) ~= "table" then return false end
    for key in pairs(value) do
        if not fields[key] then return false end
    end
    return true
end

return M
