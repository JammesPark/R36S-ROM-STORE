package.path="src/?.lua;"..package.path
local clock,probes=0,0
local dirs={["/"]="os",["/storage/roms"]="sd",["/storage/roms/gba"]="sd"}
local function path(cmd)return cmd:match("'([^']+)'") end
local U={}
function U.shq(s)return "'"..s.."'" end
function U.trim(s)return s:gsub("^%s+",""):gsub("%s+$","") end
function U.is_dir(p)probes=probes+1;return dirs[p]~=nil end
function U.read_file(p)if p=="/storage/.config/emulationstation/es_systems.cfg" then return string.rep("<system><name>gba</name><path>/storage/roms/gba</path></system>",50) end end
function U.exec_ok(cmd)probes=probes+1;if cmd:find("test -L",1,true) then return false end;return dirs[path(cmd)]~=nil end
function U.capture(cmd)probes=probes+1;local p=path(cmd);local d=dirs[p];if not d then return "" end;if cmd:find("readlink") then return p end;return d.." 1000 100 900 10% "..(d=="os" and "/" or p) end
love={timer={getTime=function()return clock end}}
package.loaded["lib.util"]=U
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded.config={PORTS_DIR="/storage/roms/ports"}
local R=require("core.romstorage")
assert(R.validate_cached("/storage/roms/gba","gba"))
local first=probes
assert(first<70,"duplicate ES paths caused excessive probes: "..first)
for i=1,15000 do assert(R.validate_cached("/storage/roms/gba","gba")) end
assert(probes==first,"rendering repeated storage probes")
dirs["/storage/roms"]="os";dirs["/storage/roms/gba"]="os"
assert(not R.validate("/storage/roms/gba","gba"),"fresh install validation reused stale cache")
clock=11
assert(not R.validate_cached("/storage/roms/gba","gba"))
print("ROM PERF: 15000 cached checks, zero repeated probes; fresh writes refuse removed storage")
local function read(p)local h=assert(io.open(p));local s=h:read("*a");h:close();return s end
local main=read("src/main.lua")
assert(main:find("if cur:on_start() ~= false then return end",1,true))
local store=read("src/ui/screens/store.lua")
assert(not store:find("function S:on_start()",1,true))
assert(main:find("App.open_downloads(true)",1,true))
print("START: catalog retains original global downloads shortcut")
