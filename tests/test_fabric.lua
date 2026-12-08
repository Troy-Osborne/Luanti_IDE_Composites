local path="games/luanti_ide_lab/mods/lab_fabric/"
local f=dofile(path.."fabric.lua")
local a=dofile(path.."assembly.lua")
local count=0
for _,suite in ipairs({f.selftest(),a.selftest()}) do for id,ok in pairs(suite) do assert(ok,id);count=count+1 end end
print("Fabric and assembly: "..count.." checks passed")
