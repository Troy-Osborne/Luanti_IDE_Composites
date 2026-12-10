local m=dofile("games/luanti_ide_lab/mods/lab_machines/drive.lua")
local n=0
for k,v in pairs(m.selftest()) do assert(v==true,k);n=n+1 end
print(n.." passed")
for _,r in ipairs(m.campaign()) do print(r.mode,r.reached,r.trials,r.steps,r.remaining) end
