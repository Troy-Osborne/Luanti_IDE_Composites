local m=dofile("games/luanti_ide_lab/mods/lab_routes/model.lua")
for k,v in pairs(m.selftest()) do assert(v==true,k) end
print("Route model checks passed")
