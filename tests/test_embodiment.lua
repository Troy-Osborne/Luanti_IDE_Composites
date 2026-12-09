local mods = "games/luanti_ide_lab/mods/"
local path = mods .. "lab_embodiment/"
local values = dofile(path .. "values.lua")
local topology = dofile(mods .. "lab_fabric/assembly.lua")
local machines = dofile(mods .. "lab_machines/model.lua")
local rig = assert(loadfile(path .. "rig.lua"))(values, topology, machines)
local vm = assert(loadfile(path .. "vm.lua"))(values)
local snn = assert(loadfile(path .. "snn.lua"))(values)
local model = assert(loadfile(path .. "body.lua"))(values, rig, vm, snn)
local examples = dofile(path .. "examples.lua")
local checks = assert(loadfile(path .. "checks.lua"))(values, rig, vm, snn, model, topology, examples)
local results = checks()
for name, passed in pairs(results) do assert(passed == true, name) end
print("Composite VM and body checks passed: " .. #values.keys(results))
