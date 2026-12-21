package.path="src/?.lua;src/?/init.lua;"..package.path
local reads,scans,probes,finds,snapshots=0,0,0,0,0
local now=0
local present=true
local files={
 ["roms_installed.json"]={rom={id="rom",name="Test ROM",dest_dir="/storage/roms2/gba",system="gba",entries={"game.gba"},card="SD2"}},
 ["installed.json"]={}
}
love={filesystem={read=function(path)reads=reads+1;return path end},timer={getTime=function()return now end}}
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded["config"]={PORTS_DIR="/storage/roms/ports"}
package.loaded["lib.json"]={decode=function(path)return files[path]end}
package.loaded["lib.util"]={exists=function(path)probes=probes+1;return present and path=="/storage/roms2/gba/game.gba" end}
package.loaded["core.romstorage"]={validate_cached=function(path,system)return path=="/storage/roms2/gba" and system=="gba" end}
local Scan={time=-1,ports={}}
function Scan.refresh(force)
 scans=scans+1
 Scan.time=now
end
function Scan.find(p)
 assert(Scan.time>=0,"port status used uninitialized scan")
 finds=finds+1
 if p.id=="tool" then return {"tool.sh"} end
end
function Scan.snapshot(path)
 snapshots=snapshots+1
 return {ports={}}
end
function Scan.find_in_snapshot()return nil end
package.loaded["core.scan"]=Scan
package.loaded["core.portstorage"]={get=function(card)return {readable=true,path=card=="sd1" and "/storage/roms/ports" or "/storage/roms2/ports"}end}
local M=require("core.manifest")
local R=require("core.rom_installed")
M.load();R.load()
assert(reads==2 and scans==0 and probes==0)
for i=1,15988 do assert(M.status({id="missing"..i,section="games"})=="none") end
assert(reads==2 and scans==0 and probes==0)
local game={id="rom",section="games"}
assert(M.status(game)=="installed")
assert(M.location_cards(game).sd2 and not M.location_cards(game).sd1)
assert(#R.list({by_id={rom=game}})==1)
assert(scans==0 and probes==1)
now=6;present=false
assert(M.status(game)=="none")
assert(#R.list({by_id={rom=game}})==0)
assert(scans==0)
local tool={id="tool",section="tools",version=""}
assert(M.status(tool)=="installed" and scans==1 and finds==1)
assert(M.status(tool)=="installed" and scans==1 and finds==1)
now=8;M.rescan(true)
assert(scans==2)
M.refresh_locations();assert(snapshots==2)
local f=assert(io.open("src/main.lua","rb"));local main=f:read("*a");f:close()
local step=assert(main:match('L%("Lendo ROMs instaladas%.%.%."%).-L%("Preparando ferramentas%.%.%."%)'))
assert(not step:find("Manifest.rescan",1,true))
assert(step:find('require("core.rom_installed").load',1,true))
print("Installed startup: no port scan or disk presence probes during boot; own registry and SD2 verified; on-demand tools and fresh scans preserved")
