package.path="src/?.lua;"..package.path
local logs={}
package.loaded["lib.util"]={log=function(...) logs[#logs+1]={...} end}
package.loaded["lib.i18n"]={L=function(x)return x end}
package.loaded["ui.theme"]={}
package.loaded["ui.gfx"]={}
package.loaded["config"]={}
local time=0
love={graphics={},timer={getTime=function()return time end}}
local Jobs=require("core.frame_jobs")
Jobs.enabled=true
local S=require("ui.screens.splash")
local calls=0
local completed=false
S:enter({steps={{"catalog",function()
  assert(Jobs.running==nil,"startup must not be a cooperative job")
  for i=1,15988 do
    Jobs.checkpoint(i)
    calls=calls+1
    time=time+.00001
  end
end},{"space",function()calls=calls+1 end}},on_done=function()completed=true end})
S:update()
assert(calls==0,"must show splash before work")
S.drawn=true
S:update()
assert(calls==0 and S.msg=="catalog" and S.pending)
S:update()
assert(calls==0,"must render the correct stage before blocking")
S.drawn=true
S:update()
assert(calls==15988 and S.completed==1 and #Jobs.queue==0)
S:update()
assert(calls==15988 and S.msg=="space")
S.drawn=true
S:update()
assert(calls==15989 and S.completed==2)
S:update()
assert(completed)
local json=require("lib.json")
local count=0
local a=json.decode('{"list":[1,2,3],"ok":true}')
local b=json.decode('{"list":[1,2,3],"ok":true}',function() count=count+1 end)
assert(a.list[3]==b.list[3] and a.ok==b.ok and count>0)
local done=false
Jobs.start(function()for i=1,256 do time=time+.001;Jobs.checkpoint(i) end end,function(ok)assert(ok);done=true end)
Jobs.update(.004)
assert(not done,"normal cooperative jobs must still yield")
while not done do Jobs.update(.004) end
print("PASS: direct boot, real step progress, JSON parity and cooperative post-boot jobs")

-- A heavy catalog stage uses the existing larger boot slice, while simple
-- stages still complete directly. No stage is counted before completion.
local count2,finished,entered,draws=0,false,0,0
local fake_current=nil
S:enter({steps={{"catalog",function()
  entered=entered+1
  assert(Jobs.running==coroutine.running())
  for i=1,15988 do
    count2=count2+1
    time=time+.000025
    Jobs.checkpoint(i)
  end
  fake_current={total=count2}
end,cooperative=true},{"space",function()assert(fake_current.total==15988) end}},
on_done=function()finished=true end})
local frames=0
while not finished do
  Jobs.update(.040)
  S:update()
  if S.running then
    assert(S.completed==0 and not fake_current,"partially published catalog")
    draws=draws+1
  end
  S.drawn=true
  frames=frames+1
  assert(frames<40,"unbounded boot frame count")
end
assert(entered==1 and count2==15988 and S.completed==2 and #Jobs.queue==0)
assert(draws>=2 and draws<=15)
-- A failing cooperative stage must not leave the splash permanently busy.
local recovered=false
S:enter({steps={{"bad",function()error("synthetic error") end,cooperative=true},
 {"next",function()recovered=true end}}})
for i=1,20 do Jobs.update(.040);S:update();S.drawn=true end
assert(recovered and S.done and not S.running and #Jobs.queue==0)
print("PASS: opt-in cooperative boot catalog, bounded slices, atomic completion and error recovery")
