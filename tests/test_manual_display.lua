package.path="src/?.lua;"..package.path
local D=require("core.manual_display")
local w,h=640,480
local refuse=false
local window={getMode=function()return w,h,{fullscreen=false,display=1}end,
getFullscreenModes=function()return {{width=720,height=720},{width=640,height=480}}end,
setMode=function(x,y)if refuse and x==720 then return false end;w,h=x,y;return true end}
assert(#D.list(window)==2)
assert(not D.try(window,999,999))
local old=assert(D.try(window,720,720));assert(w==720 and h==720)
assert(D.restore(window,old) and w==640 and h==480)
refuse=true;assert(not D.try(window,720,720) and w==640 and h==480)
print("Manual resolution: supported modes, reject invalid mode, restore previous")
