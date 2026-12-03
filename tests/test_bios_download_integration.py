#!/usr/bin/env python3
"""Synthetic archive only; no network or BIOS content."""
import os, pathlib, subprocess, tempfile, zipfile
root=pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    d=pathlib.Path(tmp)
    good=d/"good.zip"
    with zipfile.ZipFile(good,"w") as z:z.writestr("test.txt","synthetic")
    bad=d/"bad.zip"
    data=good.read_bytes()
    bad.write_bytes(data.replace(b"synthetic",b"corrupted"))
    assert good.stat().st_size==bad.stat().st_size
    script=d/"fetch.sh"
    script.write_text('#!/bin/sh\ncp "$FIXTURE" "$3"\n# Simulate AeUX returning without creating the rc file.\nif [ "$FAKE_RC" = stall ]; then\n  printf "%s\\n" "$$" > "$4.owner"\n  while :; do sleep 0.05; done\nfi\nexit "${FAKE_RC:-0}"\n'.replace('\\${','${'))
    lua=d/"test.lua"
    lua.write_text('''package.path="src/?.lua;src/?/init.lua;"..package.path
local M=require("core.bios_download")
local base=assert(os.getenv("TESTDIR"))
local time=0
local env={now=function()return time end,sleep=function(t)time=time+t;os.execute("sleep 0.01")end,
 cancelled=function()return false end,phase=function()end,progress=function()end,
 register=function()end,unregister=function()end,hash=function()error("unexpected hash")end,note=print}
local job={app_bios=base,fetch_sh=base.."/fetch.sh",url="https://example.invalid/synthetic.zip",size=tonumber(os.getenv("SIZE")),
 tools={zip={kind="unzip",bin="unzip",name="unzip"}}}
local dest=base.."/result.zip"
local ok,code=M.run(job,dest,env)
local want=os.getenv("EXPECT")
if want=="ok" then assert(ok,tostring(code));assert(io.open(dest,"rb"))
else assert(not ok and code==want,tostring(code));assert(not io.open(dest,"rb")) end
''')
    for fixture,rc,expect in [(good,"0","ok"),(good,"stall","ok"),(bad,"0","integrity"),(good,"22","download")]:
        (d/"result.zip").unlink(missing_ok=True)
        subprocess.run(["luajit",str(lua)],cwd=root,env=dict(os.environ,TESTDIR=tmp,FIXTURE=str(fixture),FAKE_RC=rc,SIZE=str(good.stat().st_size),EXPECT=expect),check=True,timeout=20)
print("PASS BIOS archive validation, wrapper completion and explicit HTTP rejection")
