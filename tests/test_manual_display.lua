package.path="src/?.lua;"..package.path
local D=require("core.manual_display")
local w,h=640,480
local refuse=false
local window={getMode=function()return w,h,{fullscreen=false,display=1}end,
getFullscreenModes=function()return {{width=720,height=720},{width=640,height=480}}end,
setMode=function(x,y)if refuse and x==720 then return false end;w,h=x,y;return true end}
assert(#D.list(window)==12)
local listed={}
for _,m in ipairs(D.list(window)) do listed[m.label]=m end
assert(listed["480x320"] and listed["1920x1080"] and listed["720x720"].reported)
window.getFullscreenModes=function()return {{width=640,height=480}} end
assert(#D.list(window)==12,"single-mode firmware must still show full manual list")
window.getFullscreenModes=function() error("not supported") end
assert(#D.list(window)==12,"missing SDL enumeration must still show full manual list")
assert(not D.try(window,999,999))
local old=assert(D.try(window,720,720));assert(w==720 and h==720)
assert(D.restore(window,old) and w==640 and h==480)
refuse=true;assert(not D.try(window,720,720) and w==640 and h==480)
refuse=false;local old=assert(D.try(window,1024,600));assert(w==1024 and h==600);assert(D.restore(window,old))
window.setMode=function(x,y)if x==720 then w,h=640,480;return true end;w,h=x,y;return true end
assert(not D.try(window,720,720) and w==640 and h==480,"reject silent driver fallback")
-- Regression: getMode can remain stale while graphics reports the real output.
local gw,gh=640,480
love={graphics={getDimensions=function()return gw,gh end}}
window.getMode=function()return 640,480,{fullscreen=false,display=1,minwidth=640,minheight=480} end
window.setMode=function(x,y,f)
  assert(f.minwidth==nil or x==640,"old mode flags must not leak into exclusive request")
  if x==1280 then assert(f.fullscreentype=="exclusive" and f.vsync==1);gw,gh=x,y
  elseif x==0 then assert(f.fullscreentype=="desktop");gw,gh=1280,720
  else gw,gh=640,480 end
  return true
end
assert(D.try(window,1280,720))
assert(D.current(window)==1280)
assert(not D.try(window,1920,1080))
assert(gw==640 and gh==480 or gw==1280 and gh==720)
assert(D.auto(window) and gw==1280 and gh==720)
love.graphics.getDimensions=function()return 0,0 end
assert(D.current(window)==nil,"invalid graphics size is not a successful mode")
love.graphics.getDimensions=function()return gw,gh end
assert(D.identify("Powkiddy X55").w==1280)
assert(D.identify("Anbernic RG CubeXX").h==720)
assert(D.identify("R36S").w==640)
assert(D.identify("R36S Plus-V20 2025-03-18").w==720)
print("Manual resolution: explicit Lira flags, actual graphics dimensions, fixed driver rejection, automatic desktop and model recognition OK")
