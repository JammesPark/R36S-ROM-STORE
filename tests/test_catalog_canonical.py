#!/usr/bin/env python3
"""Run the actual normalization code under LÖVE, including native UTF-8."""
import os
import pathlib
import subprocess
import tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
LUA=r'''
package.path=os.getenv("R36S_PROJECT").."/src/?.lua;"..os.getenv("R36S_PROJECT").."/src/?/init.lua;"..package.path
package.loaded["config"]={}
local I=require("lib.i18n")
local C=require("core.catalog")
local Cats=require("core.categories")
local U=require("lib.util")
local baseline=os.getenv("R36S_CATALOG_BASELINE")
local Old=baseline and assert(loadfile(baseline))() or nil
local data={categories={},ports={},news={{id="rom-1",type="new",date="2026-12-05",text="Novidade"}}}
for i=1,55 do
 data.categories[i]={id="sys"..i,name="System "..i}
end
data.categories[#data.categories+1]={id="testes_de_controles",name="Controller tests"}
data.categories[#data.categories+1]={id="cps3",name="CPS3"}
data.categories[#data.categories+1]={id="legacy",name="Legacy System"}
local titles={"Jogo","Pokémon","日本語","Игра","Ação","Game [Europe]","Game (USA, Japan)"}
local regions={"USA","EU","","JP","BR","", ""}
local sizes={32768,65536,131072,262144,1048576,16777216,33554432,9876543}
for i=1,15988 do
 local system="sys"..((i-1)%55+1)
 local name=titles[(i-1)%#titles+1].." "..i..".zip"
 data.ports[i]={id="own-"..system.."-"..i,name=name,original_name=name,section="games",system_id=system,category=system,
   size_bytes=sizes[(i-1)%#sizes+1],download_url="https://example.invalid/"..system.."/"..i.."%20%28USA%29.zip",
   cover="https://example.invalid/covers/"..system.."/"..i..".jpg",
   region_tag=regions[(i-1)%#regions+1],description=i%3==0 and "Descrição" or nil,
   description_en=i%4==0 and "Description" or nil,description_ru=i%5==0 and "Описание" or nil}
end
local function add(v)data.ports[#data.ports+1]=v end
add({id="legacy-1",name="Legacy",section="games",system="Legacy System",category="legacy",size="2 MB"})
add({id="test-category",name="Test",section="games",system_id="testes_de_controles",category="testes_de_controles",test_type="analogicos"})
add({id="tool",name="Tool",section="tools",category="testes_de_analogicos"})
add({id="extra",name="Extra",section="games",system_id="extra",category="extra"})
add({id="trim",name="Whitespace",section="games",system_id=" sys1 ",category=" sys1 "})
add({id="missing",name="Missing system",section="games",category="legacy"})
add({id="own-sys1-1",name="Duplicate",section="games",system_id="sys1",category="sys1"})
add({id="bad"})
local function equal(a,b,seen)
 if type(a)~=type(b) then return false end
 if type(a)~="table" then return a==b end
 seen=seen or {};if seen[a]==b then return true end;seen[a]=b
 for k,v in pairs(a) do if not equal(v,b[k],seen) then return false end end
 for k in pairs(b) do if a[k]==nil then return false end end
 return true
end
local function run(parser)
 collectgarbage("collect")
 local start=love.timer.getTime()
 local r=assert(parser.parse(data))
 return r,love.timer.getTime()-start
end
function love.load()
 for _,lang in ipairs({"pt-BR","en","es","ru"}) do
  I.set(lang);Cats.relocalize()
  local a=run(C)
  assert(#a.ports==15994 and #a.warnings==2)
  assert(a.ports[1].category_id=="sys1" and a.ports[1].name=="Jogo 1" and a.ports[1].region_tag=="US")
  assert(a.by_id["test-category"].test_type=="analogicos")
  assert(a.by_id["legacy-1"].category_id=="legacy")
  assert(a.by_id.trim.category_id=="sys1")
  assert(a.by_id.tool.section=="tools")
  assert(a.by_id["own-sys1-1"].download_url==data.ports[1].download_url)
  if Old then local b=run(Old);assert(equal(a,b),"output parity "..lang) end
 end
 if Old then
  I.set("pt-BR");Cats.relocalize()
  local old,new={},{}
  for i=1,7 do
   if i%2==1 then
    local _,a=run(Old);local _,b=run(C);old[i],new[i]=a,b
   else
    local _,b=run(C);local _,a=run(Old);old[i],new[i]=a,b
   end
  end
  table.sort(old);table.sort(new)
  print(string.format("Canonical benchmark (LÖVE, synthetic 15988 ROMs): baseline %.4f s, candidate %.4f s, change %.2f%%",old[4],new[4],100*(new[4]/old[4]-1)))
 end
 print("Canonical catalog: parity, legacy fallback, UTF-8, regions, URLs and four languages OK")
 love.event.quit(0)
end
'''
with tempfile.TemporaryDirectory() as d:
    p=pathlib.Path(d)
    (p/"main.lua").write_text(LUA)
    (p/"conf.lua").write_text("function love.conf(t) t.window=false; t.modules.audio=false end\n")
    subprocess.run(["love",d],cwd=ROOT,env=dict(os.environ,R36S_PROJECT=str(ROOT),SDL_VIDEODRIVER="dummy",SDL_AUDIODRIVER="dummy"),check=True,timeout=45)
