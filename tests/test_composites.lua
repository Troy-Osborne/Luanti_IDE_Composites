local root="games/luanti_ide_lab/mods/"
local m=dofile(root.."lab_cognition/model.lua")
local d=dofile(root.."lab_machines/drive.lua")
local c=dofile(root.."lab_cognition/composite.lua")(m,d)
local n=0;for k,v in pairs(c.selftest()) do assert(v==true,k);n=n+1 end
print(n.." composite checks passed")
for _,r in ipairs(c.campaign()) do print(r.condition,r.controller,r.memory,r.reached,r.trials,r.actions,r.residual) end
