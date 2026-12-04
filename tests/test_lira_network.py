#!/usr/bin/env python3
"""Exercise actual fetch thread and wrapper with controlled network failures."""
import json, os, pathlib, subprocess, tempfile
ROOT=pathlib.Path(__file__).resolve().parents[1]
FETCH=ROOT/"port/r36sromstore/bin/fetch.sh"
THREAD=ROOT/"src/threads/fetch_thread.lua"
HARNESS=r'''
package.loaded["love.timer"]=true
local output=os.getenv("OUT")
local n=0
local result
love={timer={getTime=os.clock},thread={getChannel=function(name)
  if name:match("_req$") then return {demand=function()
    n=n+1
    if n>1 then return {t="quit"} end
    return {kind="own_catalog",id="test",url="https://example.invalid/catalog.zlib",out=output}
  end} end
  return {push=function(_,m) result=m end}
end}}
assert(loadfile(os.getenv("THREAD")))(os.getenv("FETCH"),"test")
assert(result and result.ok==(os.getenv("EXPECT")=="1"))
if result.ok then
  local f=assert(io.open(output,"rb")); assert(f:read("*a")=="catalog"); f:close()
else
  assert(result.reason:find(os.getenv("REASON"),1,true),result.reason)
  assert(not io.open(output,"rb"))
end
'''
FAKE=r'''#!/usr/bin/python3
import json,os,pathlib,sys
args=sys.argv[1:]
mode=os.environ["R36S_TEST_SCENARIO"]
assert mode in ("normal","ipv4","certificate","offline","resume","stalled"),mode
p=pathlib.Path(os.environ["TRACE"])
with p.open("a") as f:
    f.write(json.dumps({"args":args,"ld":os.environ.get("LD_LIBRARY_PATH")})+"\n")
out=pathlib.Path(args[args.index("-o")+1])
if mode=="certificate":
    sys.exit(60)
if mode=="offline":
    sys.exit(6)
if mode=="ipv4" and "-4" not in args:
    sys.exit(28)
if mode in ("resume","stalled"):
    payload=b"0123456789ABCDEF"*8
    if "-C" in args:
        assert out.read_bytes()==payload[:32]
        if mode=="resume":
            with out.open("ab") as f:f.write(payload[32:])
    else:out.write_bytes(payload[:32])
else:out.write_bytes(b"catalog")
'''
with tempfile.TemporaryDirectory() as tmp:
    d=pathlib.Path(tmp);curl=d/"curl";curl.write_text(FAKE);curl.chmod(0o755)
    env=dict(os.environ,PATH=str(d)+":"+os.environ["PATH"],
             FETCH=str(FETCH),THREAD=str(THREAD),OUT=str(d/"catalog"),TRACE=str(d/"trace"),
             R36SBR_LD_SET="1",R36SBR_LD_ORIG="/original-test-library",
             LD_LIBRARY_PATH="/injected-test-library")
    for mode,ok,reason,count in [("normal",True,"",1),("ipv4",True,"",2),
                                 ("certificate",False,"rc=60",1),("offline",False,"rc=6",2)]:
        for p in (d/"catalog",d/"trace"):
            if p.exists():p.unlink()
        subprocess.run(["luajit","-"],input=HARNESS,text=True,check=True,timeout=15,
            env=dict(env,R36S_TEST_SCENARIO=mode,EXPECT=str(int(ok)),REASON=reason))
        records=[json.loads(x) for x in (d/"trace").read_text().splitlines()]
        assert len(records)==count
        for r in records:
            assert r["ld"]=="/original-test-library"
            a=r["args"]
            assert a[0]=="-q" and "--proto" in a and "--proto-redir" in a
            assert "-k" not in a and "--insecure" not in a
            assert a[a.index("--max-filesize")+1]=="4194304"
        if mode=="ipv4":assert "-4" in records[-1]["args"]
    (d/"trace").unlink()
    part=d/"part";pid=d/"pid";rc=d/"rc"
    resumed=subprocess.run(["sh",str(FETCH),"get","https://example.invalid/rom",str(part),str(pid),str(rc),"0","1","128"],
                   env=dict(env,R36S_TEST_SCENARIO="resume"),timeout=15)
    assert resumed.returncode==0,(resumed.returncode,(d/"trace").read_text(),rc.read_text())
    assert part.read_bytes()==b"0123456789ABCDEF"*8 and rc.read_text().strip()=="0", (part.read_bytes(),rc.read_text(),(d/"trace").read_text())
    records=[json.loads(x) for x in (d/"trace").read_text().splitlines()]
    assert len(records)==2 and "-C" in records[1]["args"]
    assert all("--proto-redir" in r["args"] and "-k" not in r["args"] for r in records)
    (d/"trace").unlink();part.unlink()
    stalled=subprocess.run(["sh",str(FETCH),"get","https://example.invalid/rom",str(part),str(pid),str(rc),"0","1","128"],env=dict(env,R36S_TEST_SCENARIO="stalled"),timeout=15)
    assert stalled.returncode==18 and rc.read_text().strip()=="18" and part.stat().st_size==32
    assert len((d/"trace").read_text().splitlines())==2
    (d/"trace").unlink();part.unlink()
    rejected=subprocess.run(["sh",str(FETCH),"get","https://example.invalid/rom",str(part),str(pid),str(rc),"0","1"],env=dict(env,R36S_TEST_SCENARIO="certificate"),timeout=15)
    assert rejected.returncode==60 and rc.read_text().strip()=="60" and not part.exists()
    records=[json.loads(x) for x in (d/"trace").read_text().splitlines()]
    assert len(records)==1 and "-k" not in records[0]["args"] and "--insecure" not in records[0]["args"]
print("Lira 0.5.6 adaptation: original environment, strict HTTPS, IPv4 retry, DNS/TLS diagnostics and partial resume passed")
