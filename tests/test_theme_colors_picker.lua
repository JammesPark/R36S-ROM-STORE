package.path="src/?.lua;"..package.path
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded["ui.theme"]={}
package.loaded["ui.gfx"]={}
App={pop=function()end}
local selected="original"
package.loaded["core.themes"]={color_id=function()return selected end,set_color=function(id)selected=id;return true end}
local P=require("ui.screens.colors")
local ps=setmetatable({},{__index=P});ps:enter()
ps:action("right");ps:action("a");assert(selected=="blue")
ps:action("x");assert(selected=="original" and ps.sel==1)
print("PASS palette picker selection and original reset")
