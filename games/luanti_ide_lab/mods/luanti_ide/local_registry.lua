-- Trusted game/mod extension API. No host connection required.
local entries = {}
local api = {}

function api.register(name, descriptor, handler)
    assert(type(name) == "string" and name:match("^[%w_.%-]+$") and #name <= 128,
        "invalid local capability name")
    assert(not entries[name], "duplicate local capability: " .. name)
    assert(type(descriptor) == "table" and type(descriptor.description) == "string",
        "description required")
    assert(type(handler) == "function", "handler required")
    entries[name] = {description = descriptor.description, input = descriptor.input, handler = handler}
end

function api.catalog()
    local result = {}
    for name, entry in pairs(entries) do
        result[#result + 1] = {name = name, description = entry.description, input = entry.input}
    end
    table.sort(result, function(a, b) return a.name < b.name end)
    return result
end

function api.invoke(name, args, context)
    if type(name) ~= "string" or not entries[name] then
        return {ok = false, error = "unknown local capability"}
    end
    if type(args) ~= "table" then return {ok = false, error = "arguments must be an object"} end
    local ok, result = pcall(entries[name].handler, args, context)
    if not ok then return {ok = false, error = "local capability failed"} end
    return {ok = true, result = result}
end

api.register("core.echo", {description = "Return arguments", input = {message = "hello"}},
    function(args) return args end)
api.register("math.add", {description = "Add two bounded numbers", input = {a = 2, b = 3}},
    function(args)
        local a, b = args.a, args.b
        assert(type(a) == "number" and type(b) == "number" and a == a and b == b
            and math.abs(a) <= 1e100 and math.abs(b) <= 1e100, "bounded numbers required")
        return a + b
    end)

return api
