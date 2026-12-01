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
E=setup(false)
local first='<game><path>./R36S ROM STORE.sh</path><image>./r36sromsstore/cover.png</image><thumbnail> </thumbnail><marquee /><fanart/></game>'
local last='<game><path>R36S ROM STORE.sh</path><image/><thumbnail>./r36sromsstore/cover.png</thumbnail><marquee>./custom/logo.png</marquee><playcount>13</playcount></game>'
disk[path]="<gameList>\n"..first.."\n"..other.."\n"..last.."\n</gameList>"
assert(E.ensure()=="updated")
local count_images=0
for b in disk[path]:gmatch("<game[%s>].-</game>") do
  if b:find("R36S ROM STORE.sh",1,true) then
    assert(b:find("<image>./r36sromstore/cover.png</image>",1,true))
    assert(b:find("r36sromstore/cover.png</thumbnail>",1,true))
    count_images=count_images+1
  end
end
assert(count_images==2 and disk[path]:find(other,1,true))
assert(disk[path]:find("<marquee>./custom/logo.png</marquee>",1,true))
assert(disk[path]:find("<playcount>13</playcount>",1,true))
assert(E.ensure()==nil)
-- Actual 0.7.0 identity, not just the old image directory.
local old070='<game id="701"><path>./R36S ROMS STORE.sh</path><name>R36S ROMS STORE</name><image>./r36sromsstore/cover.png</image><thumbnail>./r36sromsstore/cover.png</thumbnail><marquee>./r36sromsstore/logo.png</marquee><fanart>./custom/fanart.png</fanart><favorite>true</favorite><playcount>27</playcount></game>'
E=setup(false)
disk[path]="<gameList>"..other..old070.."</gameList>"
assert(E.ensure()=="updated")
assert(disk[path]:find('<game id="701">',1,true))
assert(disk[path]:find("<path>./R36S ROM STORE.sh</path>",1,true))
assert(not disk[path]:find("<path>./R36S ROMS STORE.sh</path>",1,true))
assert(disk[path]:find("<name>R36S ROM STORE</name>",1,true))
assert(disk[path]:find("<image>./r36sromstore/cover.png</image>",1,true))
assert(disk[path]:find("<marquee>./r36sromstore/logo.png</marquee>",1,true))
assert(disk[path]:find("<favorite>true</favorite><playcount>27</playcount>",1,true))
assert(disk[path]:find("<fanart>./custom/fanart.png</fanart>",1,true))
assert(disk[path]:find(other,1,true))
count=writes;assert(E.ensure()==nil and writes==count)
-- Installer deliberately preserves old executable: preserve its metadata too.
E=setup(false)
disk[dir.."/R36S ROMS STORE.sh"]="#!/bin/bash"
disk[path]="<gameList>"..old070.."</gameList>"
assert(E.ensure()=="updated")
assert(disk[path]:find(old070,1,true))
assert(disk[path]:find("<path>./R36S ROM STORE.sh</path>",1,true))
local _,ids=disk[path]:gsub('id="701"',"")
assert(ids==1,"copied launcher must not duplicate record ID")
assert(E.ensure()==nil)
-- Existing current record is authoritative, never overwrite it with old data.
E=setup(false)
disk[path]="<gameList>"..old070..'<game><path>./R36S ROM STORE.sh</path><image>./custom/new.png</image><playcount>99</playcount></game></gameList>'
assert(E.ensure()=="updated")
assert(disk[path]:find(old070,1,true))
assert(disk[path]:find("<image>./custom/new.png</image>",1,true))
assert(disk[path]:find("<playcount>99</playcount>",1,true))
assert(E.ensure()==nil)
-- Experimental never migrates an official/legacy record.
E=setup(true)
disk[path]="<gameList>"..old070..legacy.."</gameList>"
assert(E.ensure()=="added")
assert(disk[path]:find(old070,1,true) and disk[path]:find(legacy,1,true))
assert(disk[path]:find("<path>./R36S ROM STORE Experimental.sh</path>",1,true))
assert(E.ensure()==nil)
-- Alias to same Ports directory is safe, other storage must remain untouched.
E=setup(false)
local U=package.loaded["lib.util"]
U.shq=function(p)return "'"..p.."'" end
U.capture=function(cmd)
  if cmd:find("'/roms/ports'",1,true) or cmd:find("'"..dir.."'",1,true) then return dir.."\n" end
  return "/another/card/ports\n"
end
local alias=old070:gsub("%./R36S ROMS STORE.sh","/roms/ports/R36S ROMS STORE.sh"):gsub("%./r36sromsstore/","/roms/ports/r36sromsstore/")
local foreign=old070:gsub("%./R36S ROMS STORE.sh","/another/card/ports/R36S ROMS STORE.sh")
disk[path]="<gameList>"..foreign..alias.."</gameList>"
assert(E.ensure()=="updated")
assert(disk[path]:find(foreign,1,true))
assert(disk[path]:find("<path>./R36S ROM STORE.sh</path>",1,true))
assert(disk[path]:find("<image>./r36sromstore/cover.png</image>",1,true))
assert(E.ensure()==nil)
U.shq,U.capture=nil,nil
os.rename,os.remove=rename,remove
print("Gamelist: fresh official entry, legacy migration, custom art and other games preserved, experimental isolation, idempotence OK")
