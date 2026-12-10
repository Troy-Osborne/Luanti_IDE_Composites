-- A small, inspectable adaptive composite, NOT an NSR neural network.
-- Components: bearing sensor -> calibration memory -> policy -> actuator.
-- Calibration evidence comes from commanded turns and measured yaw changes.
local M={}
local pi=math.pi
local function finite(x) return type(x)=="number" and x==x and math.abs(x)<=1e6 end
local function wrap(x) return (x+pi)%(2*pi)-pi end
function M.new() return {version=1,positive=0,negative=0,unknown=0} end
function M.valid(s)
 if type(s)~="table" or s.version~=1 then return false end
 for _,k in ipairs({"positive","negative","unknown"}) do
  local v=s[k];if not finite(v) or v<0 or v%1~=0 or v>64 then return false end
 end
 return s.positive+s.negative+s.unknown<=64
end
function M.sign(s)
 if not M.valid(s) then return nil end
 if s.positive>=2 and s.positive>=s.negative+2 then return 1 end
 if s.negative>=2 and s.negative>=s.positive+2 then return -1 end
 return nil
end
function M.update(s,action,before,after)
 if not M.valid(s) or not finite(before) or not finite(after) or math.abs(before)>pi or math.abs(after)>pi or (action~="left" and action~="right") then return nil,"invalid_evidence" end
 if s.positive+s.negative+s.unknown>=64 then return nil,"evidence_limit" end
 local q={version=1,positive=s.positive,negative=s.negative,unknown=s.unknown}
 local delta=wrap(after-before)
 local expected=action=="right" and 1 or -1
 local signed=delta*expected
 if math.abs(signed)<.03 then q.unknown=q.unknown+1
 elseif signed>0 then q.positive=q.positive+1 else q.negative=q.negative+1 end
 return q
end
function M.compile(calibration,policy)
 if calibration~="fixed" and calibration~="adaptive" then return nil,"unknown_memory" end
 if policy~="seek" and policy~="idle" then return nil,"unknown_policy" end
 return {version=1,components={{id="sensor",kind="bearing"},{id="memory",kind=calibration},{id="policy",kind=policy},{id="actuator",kind="discrete_drive"}},links={{from="sensor",to="memory",type="bearing_rad"},{from="memory",to="policy",type="calibrated_bearing"},{from="policy",to="actuator",type="drive_action"}},calibration=calibration,policy=policy}
end
function M.choose(c,s,o)
 if type(c)~="table" or not M.compile(c.calibration,c.policy) or not M.valid(s) or type(o)~="table" or not finite(o.distance) or o.distance<0 or not finite(o.bearing) or math.abs(o.bearing)>pi then return nil,"invalid_contract" end
 if c.policy=="idle" or o.distance<=.4 then return "stop" end
 local sign=c.calibration=="fixed" and 1 or M.sign(s)
 if not sign then return nil,"calibration_required" end
 local desired=o.bearing>.12 and "right" or (o.bearing<-.12 and "left" or "forward")
 if sign==-1 then if desired=="right" then desired="left" elseif desired=="left" then desired="right" end end
 return desired
end
function M.selftest()
 local r={};local a=M.new();local b=M.update(a,"right",0,.15);local c=M.update(b,"left",.15,0)
 r.immutable=a.positive==0;r.needs_two=M.sign(b)==nil;r.normal=M.sign(c)==1
 local d=M.update(a,"right",0,-.15);d=M.update(d,"left",-.15,0);r.reversed=M.sign(d)==-1
 local q=M.update(a,"right",3.1,wrap(3.25));r.wrap=q.positive==1
 local f=M.update(a,"left",0,0);r.no_motion=f.unknown==1 and M.sign(f)==nil
 r.invalid=not M.update(a,"forward",0,0)
 local p=M.compile("adaptive","seek");local o={distance=4,bearing=.5}
 r.compile=#p.components==4 and #p.links==3
 r.abstain=not M.choose(p,a,o)
 r.correct=M.choose(p,c,o)=="right" and M.choose(p,d,o)=="left"
 r.stop=M.choose(p,d,{distance=.1,bearing=1})=="stop"
 r.idle=M.choose(M.compile("fixed","idle"),a,o)=="stop"
 r.invalid_policy=not M.compile("adaptive","shell")
 return r
end
return M
