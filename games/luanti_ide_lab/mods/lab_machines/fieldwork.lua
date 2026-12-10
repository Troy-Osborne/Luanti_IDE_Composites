-- Pure two-worker offer allocation and bounded terminal evidence archive.
return function(drive)
 local M={}
 local function integer(v,max) return type(v)=='number' and v>=0 and v<=max and v%1==0 end
 local function id(v) return type(v)=='string' and #v<=11 and v:match('^m[1-9]%d*$')~=nil end
 local function text(v,n) return type(v)=='string' and #v>0 and #v<=n and not v:find('%c') end
 local function copy(v) if type(v)~='table' then return v end local q={} for k,x in pairs(v) do q[k]=copy(x) end return q end
 local function same(a,b)
  if type(a)~=type(b) then return false end
  if type(a)~='table' then return a==b end
  for k,v in pairs(a) do if not same(v,b[k]) then return false end end
  for k in pairs(b) do if a[k]==nil then return false end end
  return true
 end
 local function vec(v) return type(v)=='table' and drive.observe(v,0,v)~=nil end
 local function position(v) return {x=v.x,y=v.y,z=v.z} end
 local function bid(o,g)
  if type(o)~='table' or not id(o.machine) or not integer(o.revision,1e9) or not vec(o.position) or not vec(g) or g.y~=o.position.y then return nil end
  local v=drive.observe(o.position,o.yaw,g)
  if not v or v.distance<.5 or v.distance>3 then return nil end
  -- Estimated discrete action count, not measured travel time.
  local cost=math.ceil(v.distance/.5)+math.ceil(math.abs(v.bearing)/.15)
  if cost>24 then return nil end
  return cost
 end
 function M.allocate(workers,offers)
  if type(workers)~='table' or type(offers)~='table' or #workers~=2 or #offers~=2 then return nil,'two_workers_and_offers_required' end
  if type(workers[1])~='table' or type(workers[2])~='table' or workers[1].machine==workers[2].machine then return nil,'distinct_workers_required' end
  if type(offers[1])~='table' or type(offers[2])~='table' or not text(offers[1].id,40) or not text(offers[2].id,40) or offers[1].id==offers[2].id then return nil,'distinct_offers_required' end
  local best,bestcost
  for _,perm in ipairs({{1,2},{2,1}}) do
   local a,b=bid(workers[1],offers[perm[1]].goal),bid(workers[2],offers[perm[2]].goal)
   if a and b and (not bestcost or a+b<bestcost) then
    bestcost=a+b;best={{worker=1,offer=perm[1],cost=a},{worker=2,offer=perm[2],cost=b}}
   end
  end
  if not best then return nil,'no_feasible_matching' end
  return best
 end
 local statuses={complete=true,failed=true,cancelled=true}
 local function clean(r)
  if type(r)~='table' or not text(r.id,128) or not id(r.hq) or not id(r.body) or not text(r.offer,40) or not statuses[r.status] or not text(r.reason,240) or not integer(r.steps,24) or not integer(r.revision,1e9) or not vec(r.position) or not vec(r.goal) or type(r.yaw)~='number' or math.abs(r.yaw)>math.pi or r.yaw~=r.yaw or not integer(r.bid,24) then return nil end
  if r.status=='complete' and (drive.observe(r.position,r.yaw,r.goal).distance>.4 or r.position.y~=r.goal.y) then return nil end
  local out={id=r.id,hq=r.hq,body=r.body,offer=r.offer,status=r.status,reason=r.reason,steps=r.steps,revision=r.revision,position=position(r.position),goal=position(r.goal),yaw=r.yaw,bid=r.bid,samples={}}
  local samples=r.samples or {};if type(samples)~='table' or #samples>5 then return nil end
  local n=0;for k,v in pairs(samples) do
   n=n+1;if not integer(k,5) or k<1 or k>#samples or type(v)~='table' or not vec(v.position) or not text(v.node,128) then return nil end
   out.samples[k]={position=position(v.position),node=v.node}
  end
  if n~=#samples or (r.status~='complete' and n>0) then return nil end
  return out
 end
 function M.empty() return {version=1,evicted=0,records={}} end
 function M.validate(db)
  if type(db)~='table' or db.version~=1 or not integer(db.evicted,1e9) or (db.records~=nil and type(db.records)~='table') then return nil,'invalid_archive' end
  local rows=db.records or {};if #rows>64 then return nil,'archive_limit' end
  local q=M.empty();q.evicted=db.evicted;local seen,n={},0
  for k,r in pairs(rows) do
   n=n+1;if not integer(k,64) or k<1 or k>#rows then return nil,'invalid_index' end
   local c=clean(r);if not c or seen[c.id] then return nil,'invalid_record' end
   seen[c.id]=true;q.records[k]=c
  end
  if n~=#rows then return nil,'invalid_index' end
  return q
 end
 function M.append(db,r)
  local q,why=M.validate(db);if not q then return nil,why end
  local c=clean(r);if not c then return nil,'invalid_record' end
  for _,old in ipairs(q.records) do if old.id==c.id then if same(old,c) then return q,'duplicate' end;return nil,'id_conflict' end end
  if #q.records==64 then if q.evicted==1e9 then return nil,'eviction_limit' end;table.remove(q.records,1);q.evicted=q.evicted+1 end
  q.records[#q.records+1]=c;return q
 end
 function M.recent(db,hq)
  local q,why=M.validate(db);if not q or not id(hq) then return nil,why or 'invalid_hq' end
  local out={schema='slf.hq_archive/1',headquarters=hq,evicted_worldwide=q.evicted,retained=0,complete=0,failed=0,cancelled=0,reports={}}
  for i=#q.records,1,-1 do local r=q.records[i];if r.hq==hq then out.retained=out.retained+1;out[r.status]=out[r.status]+1;if #out.reports<8 then out.reports[#out.reports+1]=r end end end
  return out
 end
 function M.selftest()
  local r={};local p=function(x,z) return {x=x,y=0,z=z} end
  local a={machine='m1',revision=0,position=p(0,0),yaw=0};local b={machine='m2',revision=0,position=p(2,0),yaw=0}
  local x={id='x',goal=p(2,1)};local y={id='y',goal=p(0,1)}
  local q=M.allocate({a,b},{x,y});r.match=q and q[1].offer==2 and q[2].offer==1
  r.infeasible=not M.allocate({a,b},{x,{id='far',goal=p(20,20)}})
  r.distinct=not M.allocate({a,a},{x,y})
  local v={id='t1',hq='m3',body='m1',offer='y',status='complete',reason='target_reached',steps=2,revision=2,position=p(0,1),goal=p(0,1),yaw=0,bid=2,samples={{position=p(0,1),node='air'}}}
  local db=M.empty();local nextdb=M.append(db,v);r.append=nextdb and #db.records==0 and #nextdb.records==1
  r.duplicate=#M.append(nextdb,v).records==1
  local bad=copy(v);bad.reason='different';r.conflict=not M.append(nextdb,bad)
  bad=copy(v);bad.position=p(0,0);r.false_success=not M.append(db,bad)
  bad=copy(v);bad.status='failed';r.no_scan_on_failure=not M.append(db,bad)
  local view=M.recent(nextdb,'m3');view.reports[1].samples[1].node='bad';r.copy=M.recent(nextdb,'m3').reports[1].samples[1].node=='air'
  r.scope=M.recent(nextdb,'m4').retained==0
  local many=M.empty();for i=1,65 do local z=copy(v);z.id='t'..i;many=M.append(many,z) end
  r.retention=#many.records==64 and many.evicted==1 and many.records[1].id=='t2' and #M.recent(many,'m3').reports==8
  r.corrupt=not M.validate({version=1,evicted=0,records={v,v}})
  r.empty_json=M.validate({version=1,evicted=0})~=nil
  return r
 end
 return M
end
