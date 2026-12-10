local m=dofile("games/luanti_ide_lab/mods/lab_routes/pipeline.lua")
local n=0;for k,v in pairs(m.selftest()) do assert(v==true,k);n=n+1 end
print(n.."/9 pipeline checks passed")
