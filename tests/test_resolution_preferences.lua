package.path="src/?.lua;"..package.path
local saved={}
local state,old=0,0
local w,h=640,480
local t=0
local D=require("core.manual_display")
local window={getMode=function()return w,h,{fullscreen=false,display=1} end,getFullscreenModes=function()return {{width=640,height=480},{width=720,height=720}} end,setMode=function(x,y)if x==0 then x,y=640,480 end;w,h=x,y;return true end}
love={window=window,timer={getTime=function()return t end},filesystem={read=function()return "display_mode="..(saved.display_mode or "auto").."\n" end}}
package.loaded["core.prefs"]={get=function(k)return saved[k] end,set=function(k,v)saved[k]=v end}
package.loaded["lib.i18n"]={L=function(x)return x end}
package.loaded["ui.theme"]={}
package.loaded["ui.gfx"]={}
App={auto_display={w=640,h=480,flags={fullscreen=false,display=1}},configure_display=function()end,toast=function()end,pop=function()end}
local S=require("ui.screens.resolution")
local function screen(params)local x=setmetatable({},{__index=S});x:enter(params);return x end
local s=screen();assert(s.items[1].auto)
assert(#s.items==13)
for i,m in ipairs(s.items) do if m.label=="720x720" then s.sel=i end end
s:action("a");assert(w==720 and saved.display_mode=="auto")
s:action("a");assert(saved.display_mode=="720x720")
s.sel=1;s:action("a");s:action("b");assert(w==720 and saved.display_mode=="720x720","cancel preserves confirmed mode")
s.sel=1;s:action("a");assert(w==640 and saved.display_mode=="auto");s:action("a")
saved.display_mode="720x720"
s=screen({boot=saved.display_mode})
assert(w==720 and saved.display_mode=="auto")
t=16;s:update();assert(w==640 and saved.display_mode=="auto")
saved.display_mode="720x720";s=screen({boot=saved.display_mode});s:action("a");assert(saved.display_mode=="720x720")
print("Resolution preferences: auto, save after confirm, safe boot re-confirmation and timeout rollback OK")
