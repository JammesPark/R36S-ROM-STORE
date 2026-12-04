package.path="src/?.lua;"..package.path
local saved={}
package.loaded["core.prefs"]={get=function(k)return saved[k]end,set=function(k,v)saved[k]=v end}
local P=require("core.performance")
P.init();assert(P.mode=="auto" and P.profile().fps==45)
P.observe({available_mb=50,total_mb=512},45);assert(P.effective=="light")
for i=1,6 do P.observe({available_mb=300,total_mb=1024},30) end
assert(P.effective=="balanced")
P.set("high");P.observe({available_mb=10},1);assert(P.effective=="high" and saved.performance=="high")
P.set("light");assert(P.profile().fps==30 and not P.profile().animations)
P.step(1,false);assert(P.mode=="balanced")
local time=0
love={timer={getTime=function()return time end}}
local J=require("core.frame_jobs")
local n,done=0,false
J.start(function() for i=1,256 do n=i;time=time+.001;J.checkpoint(i) end end,function(ok)assert(ok);done=true end)
J.update(.004);assert(n==64 and not done)
while not done do J.update(.004) end
assert(n==256)
print("adaptive performance and cooperative scheduler: OK")

-- Regression: light mode must not throttle essential startup processing.
for _,mode in ipairs({"light","balanced","high","auto"}) do
  P.set(mode)
  assert(P.work_budget(true)==.040,mode)
  local fps=P.profile().fps
  assert(math.abs(P.work_budget(false,fps)*fps-.240)<.00001)
end
local function frames_needed(budget)
  local elapsed,frames,finished=0,0,false
  J.start(function()
    for i=1,64000 do time=time+.00001;J.checkpoint(i) end
  end,function(ok) assert(ok);finished=true end)
  while not finished do
    J.update(budget);frames=frames+1
    assert(frames<1000)
  end
  return frames
end
local before=frames_needed(.004)
local after=frames_needed(P.work_budget(true))
assert(after<before/5,"startup budget regression")
print("startup scheduler regression: "..before.." -> "..after.." simulated frames")
