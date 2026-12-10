-- Local-only, typed, deterministic three-stage route composition.
local M={}
local operations={identity=true,increment=true,double=true,uppercase=true}
local function valid(k,v)
 if k=="text" then return type(v)=="string" and #v<=1024 and not v:find("%z") end
 return k=="integer" and type(v)=="number" and v==v and math.abs(v)<=1e9 and v%1==0
end
function M.run(kind,value,steps)
 if not valid(kind,value) or type(steps)~="table" or #steps~=3 then return nil,"invalid_input" end
 local n=0;for k in pairs(steps) do if type(k)~="number" or k%1~=0 or k<1 or k>3 then return nil,"invalid_steps" end;n=n+1 end
 if n~=3 then return nil,"invalid_steps" end
 local trace={}
 for i,op in ipairs(steps) do
  if type(op)~="string" or not operations[op] then return nil,"unknown_operation",trace end
  if op=="increment" or op=="double" then
   if kind~="integer" then return nil,"type_mismatch",trace end
   value=op=="increment" and value+1 or value*2
  elseif op=="uppercase" then
   if kind~="text" then return nil,"type_mismatch",trace end
   value=string.upper(value)
  end
  if not valid(kind,value) then return nil,"output_out_of_range",trace end
  trace[i]={step=i,operation=op,kind=kind,value=value}
 end
 return {kind=kind,value=value,trace=trace}
end
function M.selftest()
 local r={};local a=M.run("integer",20,{"increment","double","identity"})
 r.compose=a and a.value==42 and a.trace[1].value==21 and #a.trace==3
 r.order=M.run("integer",20,{"double","increment","identity"}).value==41
 r.text=M.run("text","hello",{"identity","uppercase","identity"}).value=="HELLO"
 r.type=not M.run("text","20",{"increment","identity","identity"})
 r.overflow=not M.run("integer",1e9,{"double","identity","identity"})
 r.unknown=not M.run("integer",1,{"shell","identity","identity"})
 r.length=not M.run("integer",1,{"identity"})
 r.fraction=not M.run("integer",1.5,{"identity","identity","identity"})
 local bad,why,trace=M.run("integer",20,{"increment","uppercase","identity"})
 r.partial=not bad and why=="type_mismatch" and #trace==1 and trace[1].value==21
 return r
end
return M
