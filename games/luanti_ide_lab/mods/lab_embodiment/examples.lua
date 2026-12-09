local M = {}

function M.program(kind, output)
    if kind == "lif" then
        local program = {
            version = 1, kind = "lif",
            neurons = {{id = "clock", bias = 0.55, leak = 1, threshold = 1}},
            outputs = {},
        }
        if output then program.outputs[output] = {neuron = "clock", on = 0.7, off = -0.2} end
        return program
    end
    local code = {
        {op = "load", dst = 1, slot = 1},
        {op = "const", dst = 2, value = 0.65},
        {op = "sub", dst = 3, a = 2, b = 1},
        {op = "store", slot = 1, a = 3},
    }
    if output then code[#code + 1] = {op = "output", port = output, a = 3} end
    return {version = 1, kind = "register", slots = 1, code = code}
end

return M
