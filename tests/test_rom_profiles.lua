package.path="src/?.lua;"..package.path
package.loaded["lib.i18n"]={L=function(s)return s end}
local P=require("core.rom_profiles")
for _,id in ipairs({"gba","psx","n64","dreamcast","saturn","psp-minis","fbneo","sgfx","neocd","wonderswancolor"}) do assert(P.visible(id,"r36s"),id) end
for _,id in ipairs({"ps2","gamecube","wii","switch","movies","launchimages","shutdownimages","unknown"}) do assert(not P.visible(id,"r36s"),id);assert(P.visible(id,"all"),id) end
local dialog,choice
App={show_dialog=function(d)dialog=d end}
P.choose(function(p)choice=p end)
assert(choice==nil and #dialog.buttons==3)
dialog.buttons[1].fn();assert(choice=="r36s")
dialog.buttons[2].fn();assert(choice=="all")
assert(dialog.buttons[3].fn==nil)
print("ROM profiles: EASYROMS allowlist, full catalog, alias mapping and selector OK")
