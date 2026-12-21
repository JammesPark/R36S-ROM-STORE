require("love.filesystem")
require("love.data")
local out=love.thread.getChannel("rom_shield_selftest")
local ok,passed=pcall(function()
 local S=require("core.rom_shield")
 if not S.self_test() then return false end
 local fixture="rom_shield_selftest.tmp"
 assert(love.filesystem.write(fixture,"abc"))
 local ok,code=S.scan_file(love.filesystem.getSaveDirectory().."/"..fixture,nil,nil,{["ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"]=true})
 love.filesystem.remove(fixture)
 if ok or code~="shield_blocked" then return false end
 local data=assert(love.filesystem.read("threads/rom_install.py"))
 local name="rom_shield_selftest.py"
 assert(love.filesystem.write(name,data))
 local path=love.filesystem.getSaveDirectory().."/"..name
 local quoted="'"..path:gsub("'","'\\''").."'"
 local pipe=io.popen("python3 "..quoted.." --shield-self-test 2>/dev/null")
 local result=pipe and pipe:read("*a") or ""
 if pipe then pipe:close() end
 love.filesystem.remove(name)
 return result:match("^ROM_SHIELD_SELF_TEST_OK%s*$")~=nil
end)
out:push({ok=ok and passed==true})
