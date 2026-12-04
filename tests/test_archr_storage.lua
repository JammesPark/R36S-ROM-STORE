package.path="src/?.lua;"..package.path
local dirs,links,readonly={},{},{}
local function path(cmd)return cmd:match("'([^']+)'") end
local U={}
function U.shq(s)return "'"..s.."'" end
function U.trim(s)return s:gsub("^%s+",""):gsub("%s+$","") end
function U.is_dir(p)return dirs[p]~=nil end
local cfg
function U.read_file(p)if p=="/storage/.config/emulationstation/es_systems.cfg" then return cfg end end
function U.exec_ok(cmd)local p=path(cmd);if cmd:find("test -L",1,true) then return links[p]~=nil end;if cmd:find("test -w",1,true) and readonly[p] then return false end;return dirs[p]~=nil end
function U.capture(cmd)local p=path(cmd);local d=dirs[p];if not d then return "" end;if cmd:find("readlink") then return links[p] or p end;return d.." 1000 100 900 10% "..(d=="os" and "/" or p) end
package.loaded["lib.util"]=U
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded.config={PORTS_DIR="/storage/roms/ports"}
local Ports=require("core.portstorage")
local ROM=require("core.romstorage")
dirs={["/"]="os",["/roms"]="os",["/storage/roms"]="sd",["/storage/roms/gba"]="sd",["/storage/roms/ports"]="sd"}
assert(ROM.get("sd1","gba").path=="/storage/roms/gba")
assert(ROM.get("sd1","gba").available)
assert(not ROM.get("sd2","gba").available)
assert(not ROM.validate("/roms/gba","gba"))
dirs["/storage/roms2"]="sd2";dirs["/storage/roms2/gba"]="sd2"
assert(ROM.get("sd2","gba").path=="/storage/roms2/gba")
dirs["/storage/roms2"]="sd";assert(not ROM.get("sd2","gba").available)
dirs["/storage/roms/gba"]="os";assert(not ROM.get("sd1","gba").available)
dirs["/storage/roms/gba"]="sd";links["/storage/roms/gba"]="/other";assert(not ROM.get("sd1","gba").available)
links={};dirs={["/"]="os",["/roms"]="sd",["/roms/gba"]="sd",["/roms2"]="sd2"};assert(ROM.get("sd1","gba").path=="/roms/gba")
assert(ROM.get("sd2","gba").path=="/roms2/gba")
dirs={["/"]="os",["/userdata/roms"]="sd",["/userdata/roms/gba"]="sd"};assert(ROM.get("sd1","gba").path=="/userdata/roms/gba")
dirs={["/"]="os",["/storage/roms"]="sd",["/storage/roms/gba"]="sd",["/storage/roms/ports"]="sd",["/run/archr/roms2"]="sd2",["/run/archr/roms2/gba"]="sd2"}
readonly["/storage/roms/ports"]=true
assert(not Ports.get("sd1").available)
assert(ROM.get("sd1","gba").available,"ROM installation must not depend on ports writable")
assert(ROM.get("sd2","gba").path=="/run/archr/roms2/gba")
assert(ROM.get("sd2","gba").available)
readonly["/storage/roms/gba"]=true;assert(not ROM.get("sd1","gba").available)
readonly["/storage/roms/gba"]=nil
dirs["/run/archr/roms2"]="os";assert(not ROM.get("sd2","gba").available)
print("ArchR storage paths: OK; native SD2, independent ROM permissions, unsafe fallback rejected")

-- Independent firmware fixtures, not physical-device certification.
local saved={}
package.loaded["core.prefs"]={get=function(k)return saved[k] end,set=function(k,v)saved[k]=v end}
local function setup(paths)
  dirs={["/"]="os"};links={};readonly={};cfg=nil;saved={}
  for path,dev in pairs(paths) do dirs[path]=dev end
  ROM.invalidate()
end
setup({["/mnt/mmc/ROMS"]="sd",["/mnt/mmc/ROMS/gba"]="sd",["/mnt/sdcard/ROMS"]="sd2",["/mnt/sdcard/ROMS/gba"]="sd2"})
assert(ROM.get("sd1","gba").path=="/mnt/mmc/ROMS/gba")
assert(ROM.get("sd2","gba").path=="/mnt/sdcard/ROMS/gba")
setup({["/userdata/roms"]="sd",["/userdata/roms/gba"]="sd"})
assert(ROM.get("sd1","gba").available)
setup({["/storage/roms"]="sd",["/storage/roms/gba"]="sd",["/storage/games-external/roms"]="sd2",["/storage/games-external/roms/gba"]="sd2"})
assert(ROM.get("sd2","gba").path=="/storage/games-external/roms/gba")
assert(ROM.get("sd2","gba").available)
setup({["/storage/roms"]="sd",["/storage/roms/gba"]="sd",["/userdata/roms"]="sd",["/userdata/roms/gba"]="sd"})
assert(ROM.select("sd1","/userdata/roms"))
assert(ROM.get("sd1","gba").path=="/userdata/roms/gba")
assert(ROM.validate("/storage/roms/gba","gba"),"old installed path still valid")
assert(not ROM.select("sd1","/etc"))
dirs["/userdata/roms"]="os";dirs["/userdata/roms/gba"]="os"
assert(not ROM.get("sd1","gba").available,"removed selected root must not fall back silently")
assert(not ROM.validate("/userdata/roms/gba","gba"))
assert(ROM.select("sd1",nil));assert(ROM.get("sd1","gba").path=="/storage/roms/gba")
print("Universal ROM storage: muOS, Knulli, ROCKNIX fixtures, manual choice, old path, removed card and OS guard OK")

-- Exact aliases from Arch R issue #8, including card2's intermediate link.
setup({["/roms"]="sd",["/storage/roms"]="sd",["/storage/roms/gba"]="sd",
       ["/roms2"]="sd2",["/run/archr/card2"]="sd2",
       ["/storage/games-external/roms"]="sd2",["/storage/games-external/roms/gba"]="sd2"})
links["/roms"]="/storage/roms"
links["/roms2"]="/storage/games-external/roms"
links["/run/archr/card2"]="/storage/games-external/roms"
cfg='<systemList><system><name>gba</name><path>/run/archr/card2/gba</path></system></systemList>'
assert(ROM.get("sd1","gba").path=="/storage/roms/gba")
assert(ROM.get("sd2","gba").path=="/storage/games-external/roms/gba")
assert(ROM.get("sd1","gba").available and ROM.get("sd2","gba").available)
links["/storage/games-external/roms/gba"]="/outside"
ROM.invalidate()
assert(not ROM.get("sd2","gba").available)
print("Arch R issue #8: canonical SD1 and SD2 aliases accepted; nested symlink rejected")
