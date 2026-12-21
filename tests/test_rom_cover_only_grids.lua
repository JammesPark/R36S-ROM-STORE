package.path = "src/?.lua;src/?/init.lua;" .. package.path
love = {graphics = {circle = function() end}}
App = {animations = function() return false end}
local T = {W=640,H=480,style={},c=setmetatable({}, {__index=function() return {} end})}
package.loaded["ui.theme"] = T
local noop = function() end
package.loaded["ui.gfx"] = setmetatable({wrap=function() error("detail panel drawn") end}, {__index=function() return noop end})
package.loaded["lib.i18n"] = {L=function(s)return s end,tr=function(s)return s end}
local CG = require("ui.covergrid")
assert(CG.columns("grid")==6 and CG.columns("grid4")==4 and CG.columns("grid5")==5)
assert(CG.columns("list")==nil and CG.columns("showcase")==nil)
for _, size in ipairs({{640,480},{480,480},{640,640}}) do
 T.W,T.H=size[1],size[2]
 for _,view in ipairs({"grid4","grid5"}) do
  local cols=CG.columns(view)
  local state={}
  local calls={}
  local function render(n,sel)
   calls={}
   CG.draw(state,{view=view,top=82,n=n,sel=sel,draw_cover=function(i,x,y,w,h)
    assert(w>0 and h>0 and x>=0 and x+w<=T.W and y>=82 and y+h<=T.H-52)
    assert(not calls[i],"duplicate cover")
    calls[i]=true
   end})
   local count=0;for _ in pairs(calls) do count=count+1 end
   assert(calls[sel],"selected cover must remain visible")
   return count
  end
  assert(render(40,1)==cols*2)
  render(40,40)
  assert(render(2,2)==2,"stale scroll must be clamped after filtering")
 end
end
local prefs={}
package.loaded["core.prefs"]={get=function(k)return prefs[k]end,set=function(k,v)prefs[k]=v end}
local themes={current="default"}
package.loaded["core.themes"]=themes
for _,name in ipairs({"core.compat","core.rom_profiles","lib.util","core.catalog","core.manifest","core.categories","core.favorites","core.tools","ui.icons","ui.coverview","ui.region","ui.portrow"})do package.loaded[name]={} end
package.loaded["core.covers"]={reset_pending=noop}
App.toast=noop
local S=require("ui.screens.store")
local screen=setmetatable({section="games",items={},sel=1,clamp=noop},{__index=S})
for i=1,40 do screen.items[i]={} end
for _,theme in ipairs({{"default","rom_view_default"},{"neongrid","rom_view_matrix"},{"voltage","rom_view_voltage"}})do
 themes.current=theme[1]
 prefs[theme[2]]="showcase"
 screen:action("r2");assert(prefs[theme[2]]=="grid4")
 screen.sel=1;screen:action("down");assert(screen.sel==5);screen:action("up");assert(screen.sel==1)
 screen:action("r2");assert(prefs[theme[2]]=="grid5")
 screen:action("down");assert(screen.sel==6)
 screen:action("r2");assert(prefs[theme[2]]=="list")
 screen:action("l2");assert(prefs[theme[2]]=="grid5")
end
print("ROM cover-only 4x2 and 5x2: OK")
