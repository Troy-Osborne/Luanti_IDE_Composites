local root="games/luanti_ide_lab/mods/lab_machines/"
local d=dofile(root.."drive.lua")
local m=dofile(root.."fieldwork.lua")(d)
local n=0;for k,v in pairs(m.selftest()) do assert(v==true,k);n=n+1 end
print(n..' fieldwork checks passed')
