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
print("Manual resolution: supported modes, reject invalid mode, restore previous")
