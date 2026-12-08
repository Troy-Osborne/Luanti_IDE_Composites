local root="games/luanti_ide_lab/mods/"
local total=0
for _,name in ipairs({"lab_panels","lab_packets"}) do
    local m=dofile(root..name.."/model.lua");local n=0
    for id,ok in pairs(m.selftest()) do assert(ok==true,name..":"..id);n=n+1 end
    total=total+n;print(name,n)
end
print("total",total)
