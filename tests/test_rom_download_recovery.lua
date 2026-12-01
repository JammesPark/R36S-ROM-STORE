package.path="src/?.lua;"..package.path
local R=require("core.rom_download_recovery")
assert(R.eligible(nil,921801,921801))
assert(R.eligible(nil,5121154,5121154))
for _,rc in ipairs({0,22,23,28,137,143}) do assert(not R.eligible(rc,921801,921801)) end
assert(not R.eligible(nil,921800,921801))
assert(not R.eligible(nil,921802,921801))
assert(not R.eligible(nil,921801,nil))
assert(not R.eligible(nil,0,0))
assert(R.accept_format("zip","") and R.accept_format("7z","") and R.accept_format("rar",""))
assert(not R.accept_format("rom_direct",""))
assert(not R.accept_format("rom_direct","123"))
assert(R.accept_format("rom_direct",string.rep("a",64)))
print("AeUX recovery: exact server size, missing status only, archive validation or SHA-256 required")
