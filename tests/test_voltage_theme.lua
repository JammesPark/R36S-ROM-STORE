package.path="src/?.lua;"..package.path
package.loaded["lib.i18n"]={L=function(s)return s end,lang="pt-BR"}
package.loaded["ui.theme"]={}
package.loaded["ui.gfx"]={}
package.loaded["lib.util"]={}
package.loaded["config"]={}
package.loaded["core.catalog"]={}
package.loaded["core.covers"]={}
package.loaded["ui.voltage"]={}
package.loaded["core.prefs"]={get=function()return "" end}
package.loaded["core.updnotice"]={pending=function()return true end}
local D=require("ui.voltage_dash")
local entries=require("ui.menu_entries").items()
assert(#entries==11)
local chosen,push=nil,nil
local S={open=function(id)chosen=id end,feat_go=function()end,exit_dialog=function()end}
App={push=function(id)push=id end}
local state={}
for i,it in ipairs(entries) do state.voltage_sel=i;D.action(S,state,"a");assert(chosen==it.id,it.id) end
state.voltage_sel=1
D.action(S,state,"right");assert(state.voltage_sel==2)
D.action(S,state,"down");assert(state.voltage_sel==4)
D.action(S,state,"left");assert(state.voltage_sel==3)
D.action(S,state,"left");assert(state.voltage_hero)
D.action(S,state,"right");assert(not state.voltage_hero)
D.action(S,state,"x");assert(push=="search")
D.action(S,state,"select");assert(push=="update")
for _,sz in ipairs({{640,480},{720,720},{640,640}}) do
 local q=D.geometry(sz[1],sz[2])
 assert(q.th>=40)
 assert(q.rx+q.rw<=sz[1]-15)
 assert(q.y+30+6*q.th+5*q.gap<=sz[2]-49)
end
print("PASS Voltage: all 11 real menu destinations, navigation, shortcuts and geometry")
