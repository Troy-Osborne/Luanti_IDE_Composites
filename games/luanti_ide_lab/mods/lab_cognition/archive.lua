-- Persistent per-body cognitive checkpoints, independent of engine storage.
return function(memory,composite)
 local M={}
 local function id(s,prefix) return type(s)=="string" and #s<=11 and s:match("^"..prefix.."[1-9]%d*$")~=nil end
 local function integer(v) return type(v)=="number" and v>=0 and v<=1e9 and v%1==0 end
 local function clean(r)
  if type(r)~="table" or not id(r.design,"d") or not integer(r.body_revision) or type(r.reverse)~="boolean" or not memory.valid(r.memory) or not composite.compile(r.recipe) then return nil end
  return {design=r.design,body_revision=r.body_revision,reverse=r.reverse,recipe={r.recipe[1],r.recipe[2],r.recipe[3],r.recipe[4]},memory={version=1,positive=r.memory.positive,negative=r.memory.negative,unknown=r.memory.unknown}}
 end
 function M.empty() return {version=1,records={}} end
 function M.validate(db)
  if type(db)~="table" or db.version~=1 or (db.records~=nil and type(db.records)~="table") then return nil,"invalid_archive" end
  local out=M.empty();local n=0
  for k,r in pairs(db.records or {}) do
   n=n+1;if n>64 or not id(k,"m") then return nil,"invalid_archive" end
   local c=clean(r);if not c then return nil,"invalid_checkpoint" end;out.records[k]=c
  end
  return out
 end
 function M.put(db,k,r)
  local out,why=M.validate(db);if not out then return nil,why end
  if not id(k,"m") then return nil,"invalid_body" end
  local c=clean(r);if not c then return nil,"invalid_checkpoint" end
  out.records[k]=c
  return M.validate(out)
 end
 function M.get(db,k,design,revision)
  local out,why=M.validate(db);if not out then return nil,why end
  if not id(k,"m") or not id(design,"d") or not integer(revision) then return nil,"invalid_body" end
  local r=out.records[k];if not r then return nil,"no_checkpoint" end
  if r.design~=design or r.body_revision>revision then return nil,"body_identity_mismatch" end
  return r
 end
 function M.remove(db,k)
  local out,why=M.validate(db);if not out then return nil,why end
  if not id(k,"m") then return nil,"invalid_body" end
  out.records[k]=nil;return out
 end
 function M.selftest()
  local r={};local a=M.empty()
  local m=memory.update(memory.new(),"right",0,-.15);m=memory.update(m,"left",-.15,0)
  local v={design="d1",body_revision=2,reverse=true,recipe=composite.recipe("adaptive","seek"),memory=m}
  local b=M.put(a,"m2",v);r.save=b~=nil and next(a.records)==nil
  local c=M.get(b,"m2","d1",3);r.restore=c and memory.sign(c.memory)==-1 and c.reverse and c.recipe[2]=="adaptive"
  c.memory.negative=0;r.defensive=M.get(b,"m2","d1",3).memory.negative==2
  r.design=not M.get(b,"m2","d9",3);r.rollback=not M.get(b,"m2","d1",1)
  r.invalid=not M.put(b,"m2",{design="d1"});r.invalid_id=not M.put(b,"m0",v)
  local d=M.remove(b,"m2");r.remove=not M.get(d,"m2","d1",3) and M.get(b,"m2","d1",3)~=nil
  r.empty_json=M.validate({version=1})~=nil
  local e=M.empty();for i=1,64 do e.records["m"..i]=v end
  r.capacity=not M.put(e,"m65",v)
  r.replace=M.put(e,"m1",v)~=nil
  r.corruption=not M.validate({version=1,records={m2={design="d1"}}})
  return r
 end
 return M
end
