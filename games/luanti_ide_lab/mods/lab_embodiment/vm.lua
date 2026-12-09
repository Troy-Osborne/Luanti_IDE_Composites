-- Bounded register VM. The descriptor is data, and cannot introduce control flow.
local values = ...
local M = {}
local bound, registers, slots = 1000000, 64, 64

local function clamp(value)
    return math.max(-1, math.min(1, value))
end

local ops = {
    const = {args = {value = "literal"}, run = function(_, _, _, i) return i.value end},
    input = {args = {port = "input"}, run = function(_, _, signals, i) return signals[i.port] end},
    load = {args = {slot = "slot"}, run = function(_, state, _, i) return state[i.slot] end},
    add = {args = {a = "reg", b = "reg"}, run = function(r, _, _, i) return r[i.a] + r[i.b] end},
    sub = {args = {a = "reg", b = "reg"}, run = function(r, _, _, i) return r[i.a] - r[i.b] end},
    mul = {args = {a = "reg", b = "reg"}, run = function(r, _, _, i) return r[i.a] * r[i.b] end},
    min = {args = {a = "reg", b = "reg"}, run = function(r, _, _, i) return math.min(r[i.a], r[i.b]) end},
    max = {args = {a = "reg", b = "reg"}, run = function(r, _, _, i) return math.max(r[i.a], r[i.b]) end},
    abs = {args = {a = "reg"}, run = function(r, _, _, i) return math.abs(r[i.a]) end},
    clamp = {args = {a = "reg"}, run = function(r, _, _, i) return clamp(r[i.a]) end},
    gt = {args = {a = "reg", b = "reg"}, run = function(r, _, _, i) return r[i.a] > r[i.b] and 1 or 0 end},
    select = {args = {test = "reg", a = "reg", b = "reg"}, run = function(r, _, _, i)
        if r[i.test] > 0 then return r[i.a] end
        return r[i.b]
    end},
    store = {args = {slot = "slot", a = "reg"}, effect = function(r, state, _, i) state[i.slot] = r[i.a] end},
    output = {args = {port = "output", a = "reg"}, effect = function(r, _, out, i) out[i.port] = r[i.a] end},
}

local function declared(ports, key)
    return type(key) == "string" and ports[key] ~= nil
end

function M.compile(program, inputs, outputs)
    if not values.fields(program, {version = true, kind = true, slots = true, code = true})
        or program.version ~= 1 or program.kind ~= "register" or not values.integer(program.slots, 0, slots)
        or not values.size(program.code, 256) or #program.code == 0 then
        return nil, "invalid_register_program"
    end
    local assigned, writes, emitted, code = {}, {}, {}, {}
    local validators = {
        literal = function(n) return values.number(n, -bound, bound) end,
        slot = function(n) return values.integer(n, 1, program.slots) end,
        reg = function(n) return values.integer(n, 1, registers) and assigned[n] end,
        input = function(port) return declared(inputs, port) end,
        output = function(port) return declared(outputs, port) end,
    }
    for index, instruction in ipairs(program.code) do
        local spec = type(instruction) == "table" and ops[instruction.op]
        if not spec then return nil, "unknown_opcode@" .. index end
        local clean = {op = instruction.op}
        for name, kind in pairs(spec.args) do
            local value = instruction[name]
            if not validators[kind](value) then return nil, "invalid_" .. name .. "@" .. index end
            clean[name] = value
        end
        if spec.run then
            if not values.integer(instruction.dst, 1, registers) then return nil, "invalid_dst@" .. index end
            clean.dst = instruction.dst
            assigned[clean.dst] = true
        elseif clean.op == "store" then
            if writes[clean.slot] then return nil, "duplicate_store@" .. index end
            writes[clean.slot] = true
        else
            if emitted[clean.port] then return nil, "duplicate_output@" .. index end
            emitted[clean.port] = true
        end
        for key in pairs(instruction) do
            if clean[key] == nil then return nil, "unexpected_operand@" .. index end
        end
        code[index] = clean
    end
    local state_size = program.slots
    local clean = {version = 1, kind = "register", slots = state_size, code = code}
    local machine = {program = clean}
    function machine.initial()
        local state = {}
        for i = 1, state_size do state[i] = 0 end
        return state
    end
    function machine.valid_state(state)
        if values.size(state, state_size) ~= state_size then return false end
        for _, n in ipairs(state) do
            if not values.number(n, -bound, bound) then return false end
        end
        return true
    end
    function machine.step(state, signals)
        local regs, next_state, out = {}, values.copy(state), {}
        for index, instruction in ipairs(code) do
            local spec = ops[instruction.op]
            if spec.run then
                local value = spec.run(regs, state, signals, instruction)
                if not values.number(value, -bound, bound) then return nil, "invalid_value@" .. index end
                regs[instruction.dst] = value
            else
                spec.effect(regs, next_state, out, instruction)
            end
        end
        return out, next_state
    end
    return machine
end

return M
