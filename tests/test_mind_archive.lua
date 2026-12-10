local root="games/luanti_ide_lab/mods/"
local m=dofile(root.."lab_cognition/model.lua")
local d=dofile(root.."lab_machines/drive.lua")
local c=dofile(root.."lab_cognition/composite.lua")(m,d)
local a=dofile(root.."lab_cognition/archive.lua")(m,c)
local n=0
for k,v in pairs(a.selftest()) do assert(v==true,k);n=n+1 end
print(n.." mind archive assertions passed")
