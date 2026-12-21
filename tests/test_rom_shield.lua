package.path="src/?.lua;"..package.path
local S=require("core.rom_shield")
local p=os.tmpname()
local function put(data)
 local f=assert(io.open(p,"wb"));f:write(data);f:close()
end
put("normal firmware bytes");assert(S.scan_file(p))
put(string.rep("x",1024*1024-5).."EICAR-STANDARD-ANTIVIRUS-".."TEST-FILE")
local ok,code=S.scan_file(p);assert(not ok and code=="shield_blocked")
put("normal firmware");ok,code=S.scan_file(p,function()return true end);assert(not ok and code=="cancelled")
os.remove(p);ok,code=S.scan_file(p);assert(not ok and code=="shield_scan")
print("ROM Shield BIOS scan: OK")
