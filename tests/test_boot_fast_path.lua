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
