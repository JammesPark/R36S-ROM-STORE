package.path="src/?.lua;"..package.path
local disk, writes={},0
local dir="/storage/roms/ports"
local path=dir.."/gamelist.xml"
local function setup(experimental)
  disk={};writes=0
  local folder=experimental and "r36sromstore_experimental" or "r36sromstore"
  for _,name in ipairs({"cover.png","logo.png","fanart.png"}) do disk[dir.."/"..folder.."/"..name]="PNG" end
  package.loaded.config={PORTS_DIR=dir,APP_DIR=dir.."/"..folder,EXPERIMENTAL_CHANNEL=experimental}
  package.loaded["core.esgamelist"]=nil
  return require("core.esgamelist")
end
package.loaded["lib.util"]={file_size=function(p)return disk[p] and #disk[p] end,read_file=function(p)return disk[p] end,write_file=function(p,s)disk[p]=s;writes=writes+1;return true end}
local rename,remove=os.rename,os.remove
os.rename=function(a,b)disk[b]=disk[a];disk[a]=nil;return true end
os.remove=function(a)disk[a]=nil;return true end
local E=setup(false)
assert(E.ensure()=="added")
local created=disk[path]
for _,tag in ipairs({"image","thumbnail","marquee","fanart"}) do
  local file=tag=="marquee" and "logo.png" or tag=="fanart" and "fanart.png" or "cover.png"
  assert(created:find("<"..tag..">./r36sromstore/"..file.."</"..tag..">",1,true))
end
assert(not created:find("r36sromsstore/",1,true))
local count=writes
assert(E.ensure()==nil and writes==count)
E=setup(false)
local other='<game><path>./Other.sh</path><image>./r36sromsstore/cover.png</image></game>'
local legacy='<game><path>./R36S ROM STORE.sh</path><image>./r36sromsstore/cover.png</image><thumbnail>r36sromsstore/cover.png</thumbnail><marquee>'..dir..'/r36sromsstore/logo.png</marquee><fanart>./custom/fanart.png</fanart><playcount>7</playcount></game>'
local original="<gameList>\r\n"..other.."\r\n"..legacy.."\r\n</gameList>\r\n"
disk[path]=original
assert(E.ensure()=="updated")
assert(disk[path..".r36sbr.bak"]==original)
assert(disk[path]:find(other,1,true))
assert(disk[path]:find("<image>./r36sromstore/cover.png</image>",1,true))
assert(disk[path]:find("<thumbnail>./r36sromstore/cover.png</thumbnail>",1,true))
assert(disk[path]:find("<marquee>./r36sromstore/logo.png</marquee>",1,true))
assert(disk[path]:find("<fanart>./custom/fanart.png</fanart>",1,true))
assert(disk[path]:find("<playcount>7</playcount>",1,true))
count=writes;assert(E.ensure()==nil and writes==count)
E=setup(false)
disk[path]="<gameList><game><path>./R36S ROM STORE.sh</path><image>./r36sromsstore/cover.png</image><fanart>./r36sromsstore/fanart.png</fanart></game></gameList>"
assert(E.ensure()=="updated" and disk[path]:find("<fanart>./r36sromstore/fanart.png</fanart>",1,true) and disk[path]:find("<thumbnail>./r36sromstore/cover.png</thumbnail>",1,true))
E=setup(true)
disk[path]="<gameList>"..legacy.."</gameList>"
assert(E.ensure()=="added")
assert(disk[path]:find(legacy,1,true),"experimental must not change official entry")
assert(disk[path]:find("<path>./R36S ROM STORE Experimental.sh</path>",1,true))
assert(disk[path]:find("<image>./r36sromstore_experimental/cover.png</image>",1,true))
count=writes;assert(E.ensure()==nil and writes==count)
os.rename,os.remove=rename,remove
print("Gamelist: fresh official entry, legacy migration, custom art and other games preserved, experimental isolation, idempotence OK")
