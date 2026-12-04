package.path="src/?.lua;"..package.path
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded.config={PORTS_DIR="/roms/ports"}
local xml
package.loaded["lib.util"]={exists=function()return true end,read_file=function()return xml end,shq=function(s)return "'"..s.."'" end}
love={filesystem={read=function()end,write=function()return true end}}
local cases={
  {"cps3","mame2003_plus","fbneo"},
  {"neogeo","mame2003_plus","fbneo"},
  {"nes","fceumm","nestopia"},
  {"snes","snes9x2010","snes9x"},
  {"gba","mgba","gpsp"},
  {"mame","mame2010","mame2003_plus"},
}
local sys={}
local function block(name,emus)
  return "<system><name>"..name.."</name><path>/storage/roms/"..name.."</path><extension>.zip</extension><command>/usr/bin/runemu.sh %ROM% -P%SYSTEM% --core=%CORE% --emulator=%EMULATOR% --controllers=&quot;%CONTROLLERSCONFIG%&quot;</command><emulators>"..emus.."</emulators></system>"
end
for _,c in ipairs(cases) do
  sys[#sys+1]=block(c[1],'<emulator name="retroarch"><cores><core>'..c[2]..'</core><core default="true">'..c[3]..'</core></cores></emulator>')
end
sys[#sys+1]=block("n64",[[<emulator name="other"/><emulator default='true' name='mupen64plus'><cores><core info="x" default='true'>mupen64plus-arch</core></cores></emulator>]])
sys[#sys+1]=block("legacy",[[<emulator name="first"><cores><core>one</core><core>two</core></cores></emulator><emulator name="standalone"/>]])
xml="<systemList>"..table.concat(sys).."</systemList>"
local Lib=require("core.library")
assert(Lib.load_systems())
for i,c in ipairs(cases) do
  local s=Lib.systems[i];local g={file="/storage/roms/"..c[1].."/test game.zip"}
  local cmd,e,k=Lib.command(s,g)
  assert(e=="retroarch" and k==c[3],c[1])
  assert(cmd:find("-P"..c[1],1,true) and cmd:find('--controllers=""',1,true))
  assert(not cmd:find("%SYSTEM%",1,true) and not cmd:find("%CONTROLLERSCONFIG%",1,true))
  Lib.set_choice(s,nil,e,c[2]);assert(select(2,Lib.choice(s,g))==c[2])
  Lib.set_choice(s,g,e,c[3]);assert(select(2,Lib.choice(s,g))==c[3])
  Lib.set_choice(s,g,nil);assert(select(2,Lib.choice(s,g))==c[2])
  Lib.set_choice(s,nil,nil);assert(select(2,Lib.choice(s,g))==c[3])
end
local e,k=Lib.choice(Lib.systems[7]);assert(e=="mupen64plus" and k=="mupen64plus-arch")
assert(#Lib.systems[7].emulators==2)
e,k=Lib.choice(Lib.systems[8]);assert(e=="first" and k=="one")
Lib.set_choice(Lib.systems[8],nil,"standalone");e,k=Lib.choice(Lib.systems[8]);assert(e=="standalone" and k==nil)
print("Arch R #6/#7: defaults, legacy config, overrides, placeholders OK")
