-- Synchronous leaky integrate-and-fire. Recurrent edges carry the previous tick's spikes.
local values = ...
local M = {}
local function weight(value) return values.number(value, -8, 8) end

function M.compile(program, sensors, actuators)
    if not values.fields(program, {
        version = true, kind = true, neurons = true, inputs = true, connections = true, outputs = true,
    }) or program.version ~= 1 or program.kind ~= "lif" or not values.size(program.neurons, 32)
        or #program.neurons == 0 then
        return nil, "invalid_lif_program"
    end
    local inputs, connections, outputs = program.inputs, program.connections, program.outputs
    if inputs == nil then inputs = {} end
    if connections == nil then connections = {} end
    if outputs == nil then outputs = {} end
    if not values.size(inputs, 128) or not values.size(connections, 128) or type(outputs) ~= "table" then
        return nil, "invalid_lif_links"
    end
    local indices, neurons = {}, {}
    for i, neuron in ipairs(program.neurons) do
        if not values.fields(neuron, {id = true, bias = true, leak = true, threshold = true, reset = true})
            or not values.id(neuron.id) or indices[neuron.id] or not weight(neuron.bias)
            or not values.number(neuron.leak, 0, 1) or not values.number(neuron.threshold, 0.01, 8)
            or (neuron.reset ~= nil and not values.number(neuron.reset, -8, 0)) then
            return nil, "invalid_neuron@" .. i
        end
        indices[neuron.id] = i
        neurons[i] = {
            id = neuron.id, bias = neuron.bias, leak = neuron.leak,
            threshold = neuron.threshold, reset = neuron.reset or 0,
        }
    end
    local input_links, recurrent_links, output_links = {}, {}, {}
    for i, link in ipairs(inputs) do
        if not values.fields(link, {port = true, to = true, weight = true})
            or type(link.port) ~= "string" or not sensors[link.port] or not indices[link.to] or not weight(link.weight) then
            return nil, "invalid_sensor_link@" .. i
        end
        input_links[i] = {port = link.port, to = indices[link.to], weight = link.weight}
    end
    for i, link in ipairs(connections) do
        if not values.fields(link, {from = true, to = true, weight = true})
            or not indices[link.from] or not indices[link.to] or not weight(link.weight) then
            return nil, "invalid_synapse@" .. i
        end
        recurrent_links[i] = {from = indices[link.from], to = indices[link.to], weight = link.weight}
    end
    for port, link in pairs(outputs) do
        if not actuators[port] or not values.fields(link, {neuron = true, on = true, off = true})
            or not indices[link.neuron] or not values.number(link.on, -1, 1) or not values.number(link.off, -1, 1) then
            return nil, "invalid_lif_output"
        end
        output_links[port] = {from = indices[link.neuron], on = link.on, off = link.off}
    end
    local machine = {program = {
        kind = "lif", version = 1, neurons = neurons, inputs = values.copy(inputs),
        connections = values.copy(connections), outputs = values.copy(outputs),
    }}
    local state_size = #neurons * 2
    function machine.initial()
        local state = {}
        for i = 1, state_size do state[i] = 0 end
        return state
    end
    function machine.valid_state(state)
        if values.size(state, state_size) ~= state_size then return false end
        for i = 1, #neurons do
            if not values.number(state[2 * i - 1], -1024, neurons[i].threshold)
                or not values.integer(state[2 * i], 0, 1) then return false end
        end
        return true
    end
    function machine.step(state, signals)
        local potential, next_state, out = {}, {}, {}
        for i, neuron in ipairs(neurons) do
            potential[i] = state[2 * i - 1] * neuron.leak + neuron.bias
        end
        for _, link in ipairs(input_links) do
            potential[link.to] = potential[link.to] + signals[link.port] * link.weight
        end
        for _, link in ipairs(recurrent_links) do
            potential[link.to] = potential[link.to] + state[2 * link.from] * link.weight
        end
        for i, neuron in ipairs(neurons) do
            local fired = potential[i] >= neuron.threshold
            next_state[2 * i - 1] = fired and neuron.reset or math.max(-1024, potential[i])
            next_state[2 * i] = fired and 1 or 0
        end
        for port, link in pairs(output_links) do
            out[port] = next_state[2 * link.from] == 1 and link.on or link.off
        end
        return out, next_state
    end
    return machine
end

return M
