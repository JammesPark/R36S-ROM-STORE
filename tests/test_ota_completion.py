#!/usr/bin/env python3
"""OTA completion regressions using the actual Lua module, native hash and fake transport."""
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
from zipfile import ZipFile, ZIP_STORED

LUA = r'''
package.path="./src/?.lua;"..package.path
package.preload["love.data"]=function() return {} end
local F=require("core.updater.formats")
local M=require("core.updater.ota_download")
local q=F.shq
local root,fixture,hash,expected=arg[1],arg[2],arg[3],tonumber(arg[4])
local function shell(s) local r=os.execute(s); return r==0 or r==true end
local function clocked(mode,cancel_after)
  local events,clock={},0
  local dir=root.."/"..mode
  assert(shell("mkdir -p "..q(dir)))
  local dest=dir.."/official.zip"
  if mode=="cache" or mode=="badcache" then
    assert(shell("cp "..q(fixture).." "..q(dest..".part")))
    if mode=="badcache" then
      local f=assert(io.open(dest..".part","r+b"));f:seek("set",20);f:write("X");f:close()
    end
  end
  local env={out={push=function(_,m)events[#events+1]=m end},
             input={pop=function()if cancel_after and clock>=cancel_after then return "cancel" end end},
             now=function()return clock end,
             sleep=function() os.execute("sleep 0.025");clock=clock+2 end}
  local job={size=expected,sha256=hash,url="https://example.invalid/"..mode,dest=dest,fetch_sh=root.."/fetch.sh"}
  if mode=="badsize" then job.size=expected+1 end
  if mode=="badsha" then job.sha256=string.rep("0",64) end
  local ok,why=M.run(job,env)
  local text={}
  for _,e in ipairs(events) do
    if e.t=="log" then text[#text+1]=e.detail end
  end
  local log=table.concat(text,"\n")
  local want={normal=true,missing=true,norc=true,retry=true,cache=true,badcache=true,
    badsize="download_size",badsha="download_hash",tls="download",stall="download",cancel="cancelled"}
  if want[mode]==true then
    assert(ok,mode..":"..tostring(why).."\n"..log)
    assert(require("core.updater.integrity").sha256_file(dest)==hash)
  else
    assert(not ok and why==want[mode],mode..":"..tostring(ok).."/"..tostring(why).."\n"..log)
    assert(not io.open(dest,"rb"),"unverified package exposed")
  end
  if mode=="missing" then assert(log:find("missing completion",1,true),log) end
  if mode=="cache" then assert(log:find("local cache",1,true) and not log:find("attempt ",1,true),log) end
  if mode=="retry" or mode=="stall" then assert(log:find("attempt 2",1,true),log) end
  if mode=="badcache" then assert(log:find("cached package rejected",1,true),log) end
  assert(F.capture("find "..q(dir).." -maxdepth 1 -name '.ota-*'"):match("^%s*$"),"staging leaked")
  print("OTA COMPLETION PASS: "..mode)
end
for _,mode in ipairs({"normal","missing","norc","retry","cache","badcache","badsize","badsha","tls","stall"}) do clocked(mode) end
clocked("cancel",4)
'''
FAKE = r'''#!/bin/sh
set -eu
echo "$$" > "$4"
case "$2" in
  */stall|*/cancel) sleep 5; exit 28 ;;
  */retry) case "$3" in *attempt-1.part) exit 28 ;; esac ;;
esac
cp "$OTA_FIXTURE" "$3"
case "$2" in
  */missing) sleep 5; exit 0 ;;
  */norc) exit 0 ;;
  */tls) exit 60 ;;
esac
echo 0 > "$5"
exit 0
'''
with tempfile.TemporaryDirectory() as d:
    root=Path(d)
    fixture=root/"fixture.zip"
    with ZipFile(fixture,"w",compression=ZIP_STORED) as z:
        z.writestr("payload", b"A"*(1024*1024+128))
    sha=hashlib.sha256(fixture.read_bytes()).hexdigest()
    (root/"fetch.sh").write_text(FAKE)
    (root/"test.lua").write_text(LUA)
    subprocess.run(["luajit",str(root/"test.lua"),d,str(fixture),sha,str(fixture.stat().st_size)],
                   env=dict(os.environ,OTA_FIXTURE=str(fixture)),check=True,timeout=30)
