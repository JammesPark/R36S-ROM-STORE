package.path="src/?.lua;src/?/init.lua;"..package.path
local R=require("core.network_retry")
for _,rc in ipairs({5,6,7,18,28,52,55,56}) do assert(R.retryable("rc="..rc)) end
for _,rc in ipairs({1,22,35,51,60,63,77,127}) do assert(not R.retryable("rc="..rc)) end
assert(not R.retryable("auto: rc=6 / IPv4: rc=60"))
assert(not R.retryable("invalid catalog") and not R.retryable("rc=600"))
local r=R.new()
local now=0
for i,d in ipairs({5,15,30,60}) do
 assert(not R.due(r,now,true,"failed","rc=6"))
 assert(not R.due(r,now+d-.1,true,"failed","rc=6"))
 now=now+d
 assert(R.due(r,now,true,"failed","rc=6") and r.count==i)
 assert(not R.due(r,now,true,"loading","rc=6"))
end
assert(not R.due(r,now+999,true,"failed","rc=6") and r.count==4)
assert(not R.due(r,now,false,"failed","rc=6") and r.count==0)
assert(not R.due(r,now,true,"failed","rc=22") and r.at==nil)
assert(not R.due(r,now,true,"failed","rc=6"))
assert(not R.due(r,now+3,true,"ok") and r.at==nil)
local connected=false
local attempts=0
local result="rc=6"
local state={state="idle",source_url=function()return "https://example.invalid/feed" end,busy=function()return false end}
function state.check(cb)
 attempts=attempts+1
 state.state=result and "error" or "uptodate";state.error=result
 cb()
end
package.loaded["config"]={}
package.loaded["core.prefs"]={get=function()return "1" end}
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded["lib.util"]={log=function()end}
package.loaded["core.update"]=state
package.loaded["core.net"]={current=function()return {connected=connected} end}
love={timer={getTime=function()return now end}}
local N=require("core.updnotice")
N.start();N.update(1);assert(attempts==0)
connected=true
N.update(1);assert(attempts==1 and N.own_failure)
N.update(1);now=now+4;N.update(1);assert(attempts==1)
result=nil;now=now+1;N.update(1);assert(attempts==2 and state.state=="uptodate")
N.reconnect();N.update(1);assert(attempts==2)
-- A TLS or authorization failure never retries automatically, even on reconnect.
for _,reason in ipairs({"rc=22","rc=60","Manifesto inválido"}) do
 package.loaded["core.updnotice"]=nil
 N=require("core.updnotice");state.state="idle";result=reason
 local before=attempts
 N.start();N.update(1);assert(attempts==before+1)
 now=now+100;N.update(1);N.reconnect();N.update(1)
 assert(attempts==before+1)
end
package.loaded["core.net"]=nil
package.loaded["lib.util"]={capture=function()return "1: lo inet 127.0.0.1/8\n2: wlan0 inet 169.254.2.1/16\n" end,
 read_file=function()return "" end,exec_ok=function()return true end,shq=function(s)return "'"..s.."'" end}
package.loaded["socket"]={udp=function()return nil end}
local Net=require("core.net")
assert(not Net.status().connected,"link-local is not usable for online services")
package.loaded["lib.util"].capture=function()return "2: wlan0 inet 192.168.1.10/24\n" end
assert(Net.status().connected)
print("Network recovery: bounded DNS retry, OTA recovery without Wi-Fi drop, auth/TLS rejection and link-local guard OK")
