package.path = "src/?.lua;src/?/init.lua;" .. package.path
local prefs, applied = {}, nil
package.loaded["lib.i18n"] = { L = function(s) return s end }
package.loaded["lib.util"] = { log = function() end }
package.loaded["ui.theme"] = {}
package.loaded["core.prefs"] = { get = function(k) return prefs[k] end, set = function(k,v) prefs[k]=v end }
package.loaded["core.net"] = {}
package.loaded["core.screencap"] = { set_fps = function(_,fps) applied=fps end, release=function() end }
local S = require("core.stream")
assert(S.fps()==10)
assert(S.set_fps(30) and S.fps()==30 and S.fps_label()=="30 FPS")
assert(not S.set_fps(60) and S.fps()==30)
S.state="on"; S.viewers=1
assert(S.set_fps(25) and applied==25 and S.active_fps()==25)
assert(S.set_fps(0) and S.fps_label()=="AUTO" and applied==15)
local q = {}
S.out={pop=function() return table.remove(q,1) end,getCount=function() return #q end}
local function stat(fps,queue,overruns)
  q[1]={t="stats",viewers=1,kbps=100,fps=fps,queue_bytes=queue or 0,overruns=overruns or 0}
  S.update()
end
for i=1,4 do stat(15) end
assert(S.target_fps()==20 and applied==20)
for i=1,2 do stat(10) end
assert(S.target_fps()==15)
for i=1,2 do stat(15,500000,1) end
assert(S.target_fps()==10)
assert(S.set_fps(30))
for i=1,4 do stat(5,500000,1) end
assert(S.target_fps()==30 and S.real_fps==5)
q[1]={t="viewers",n=0}; S.update()
assert(S.active_fps()==0 and applied==1 and S.real_fps==0)
print("stream fps ok")
