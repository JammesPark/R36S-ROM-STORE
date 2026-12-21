-- Cleanup only known stale sidecars; preserve symlinks, live PID and data.
package.path="src/?.lua;src/?/init.lua;"..package.path
local function q(s)return "'"..s:gsub("'","'\\''").."'" end
local function ok(cmd) local r=os.execute(cmd);return r==0 or r==true end
local calls=0
package.loaded["lib.util"]={shq=q,exec_ok=function(cmd)calls=calls+1;return ok(cmd)end}
local M=require("core.temp_cleanup")
local pipe=assert(io.popen("mktemp -d /tmp/romstore-cleanup.XXXXXXXX"));local dir=assert(pipe:read("*l"));pipe:close();assert(dir:match("^/tmp/romstore%-cleanup%."))
assert(ok("mkdir -p "..q(dir.."/tmp").." "..q(dir.."/save/update_cache")))
local function make(p,v,old)
  local f=assert(io.open(dir.."/"..p,"w"));f:write(v or "data");f:close()
  if old then assert(ok("touch -d '4 days ago' "..q(dir.."/"..p))) end
end
local function exists(p)return ok("test -e "..q(dir.."/"..p)) end
make("catalogo_proprio_download.zlib.tmp","old",true)
make("catalogo_proprio_download.zlib.rc","old",true)
make("catalogo_proprio_download.zlib.rc.tmp","old",true)
assert(ok("ln -s "..q(dir.."/catalogo_proprio_download.zlib").." "..q(dir.."/catalogo_proprio_download.zlib.rc.cancel")))
make("catalogo_proprio_download.zlib","valid",true)
make("tmp/theme_store_catalog.json.rc","old",true)
make("save/update_cache/update_info.json.tmp","recent")
make("save/update_cache/update_head.bin.rc","old",true)
make("save/update_cache/update_head.bin.pid","1",true)
-- Use a symlink as a conservative active-job marker, even if dangling.
assert(ok("ln -s "..q(dir.."/missing").." "..q(dir.."/save/update_cache/update_head.bin.pid.owner")))
assert(M.run(dir,dir.."/save"))
assert(calls==1,"cleanup must use one shell for all groups")
assert(not exists("catalogo_proprio_download.zlib.tmp"))
assert(not exists("catalogo_proprio_download.zlib.rc"))
assert(not exists("catalogo_proprio_download.zlib.rc.tmp"))
assert(ok("test -L "..q(dir.."/catalogo_proprio_download.zlib.rc.cancel")))
assert(exists("catalogo_proprio_download.zlib"))
assert(not exists("tmp/theme_store_catalog.json.rc"))
assert(exists("save/update_cache/update_info.json.tmp"))
assert(exists("save/update_cache/update_head.bin.rc"))
-- A live PID, malformed marker or non-regular marker protects old files.
make("catalogo_proprio_download.zlib.tmp","old",true)
local f=assert(io.open(dir.."/catalogo_proprio_download.zlib.pid","w"))
-- PID of this shell's parent (the running LuaJIT process).
local p=assert(io.popen("printf '%s' \"$PPID\""));f:write(p:read("*a"));p:close();f:close()
assert(M.run(dir,dir.."/save"))
assert(exists("catalogo_proprio_download.zlib.tmp"))
assert(ok("rm -f "..q(dir.."/catalogo_proprio_download.zlib.pid")))
make("catalogo_proprio_download.zlib.pid","not a pid",true)
assert(M.run(dir,dir.."/save") and exists("catalogo_proprio_download.zlib.tmp"))
assert(ok("rm -f "..q(dir.."/catalogo_proprio_download.zlib.pid")))
assert(ok("mkfifo "..q(dir.."/catalogo_proprio_download.zlib.pid")))
assert(M.run(dir,dir.."/save") and exists("catalogo_proprio_download.zlib.tmp"))
assert(ok("rm -f "..q(dir.."/catalogo_proprio_download.zlib.pid")))
assert(M.run(dir,dir.."/save") and not exists("catalogo_proprio_download.zlib.tmp"))
assert(not M.run(dir.."/missing",dir.."/save"))
assert(not M.run(dir.."/../bad",dir.."/save"))
-- No candidate: find must never be invoked on the ordinary startup path.
local before=calls
assert(M.run(dir.."/tmp",nil))
assert(calls==before+1)
os.execute("rm -rf -- "..q(dir))
print("PASS stale fetch sidecars, valid files, recent files and active/symlink protection")
