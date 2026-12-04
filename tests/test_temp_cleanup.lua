-- Cleanup only known stale sidecars; preserve symlinks, live PID and data.
package.path="src/?.lua;src/?/init.lua;"..package.path
local function q(s)return "'"..s:gsub("'","'\\''").."'" end
local function ok(cmd) local r=os.execute(cmd);return r==0 or r==true end
package.loaded["lib.util"]={shq=q,exec_ok=ok}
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
assert(not exists("catalogo_proprio_download.zlib.tmp"))
assert(not exists("catalogo_proprio_download.zlib.rc"))
assert(not exists("catalogo_proprio_download.zlib.rc.tmp"))
assert(ok("test -L "..q(dir.."/catalogo_proprio_download.zlib.rc.cancel")))
assert(exists("catalogo_proprio_download.zlib"))
assert(not exists("tmp/theme_store_catalog.json.rc"))
assert(exists("save/update_cache/update_info.json.tmp"))
assert(exists("save/update_cache/update_head.bin.rc"))
os.execute("rm -rf -- "..q(dir))
print("PASS stale fetch sidecars, valid files, recent files and active/symlink protection")
