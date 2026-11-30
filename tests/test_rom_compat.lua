package.path="src/?.lua;"..package.path
package.loaded["lib.util"]={}
package.loaded["lib.i18n"]={L=function(s)return s end}
local R=require("core.rom_compat")
local e={soc="rk3326",systems={gba={verified=true},psp={verified=true}}}
assert(R.classify("gba",e)=="compatible")
assert(R.classify("psp-minis",e)=="experimental")
assert(R.classify("ps2",e)=="incompatible")
assert(R.classify("wii",{soc="rk3566"})=="unverified")
assert(R.classify("gba",{soc="rk3326"})=="unverified")
assert(R.classify("gba",{systems={gba={verified=false}}})=="experimental")
R.env=e;R.cache={}
assert(not R.allowed("ps2"))
assert(not R.visible("ps2","recommended"))
assert(R.visible("ps2","all"))
assert(R.visible("psp","recommended"))
assert(not R.visible("psp","compatible"))
assert(R.visible("nes","recommended"))
print("ROM compatibility policy: OK")
