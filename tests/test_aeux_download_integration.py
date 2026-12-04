#!/usr/bin/env python3
"""Exercise the actual Lua installer with synthetic ROMs and no real network.
AeUX symptom: the full file arrives, but both status files are absent.
"""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

repo=Path(__file__).resolve().parents[1]
harness=r'''
package.path="src/?.lua;src/?/init.lua;"..package.path
local ffi=require("ffi");ffi.cdef("int usleep(unsigned int usec);")
local t=0
local result
local out={push=function(_,m)
  if m.t=="error" or m.t=="done" or m.t=="cancelled" then result=m end
end}
local input={pop=function()end}
local timer={getTime=function()return t end,sleep=function(s)t=t+s;ffi.C.usleep(10000) end}
love={timer=timer,thread={getChannel=function(n)return n=="out" and out or input end},
 filesystem={read=function(p)local f=assert(io.open("src/"..p,"rb"));local s=f:read("*a");f:close();return s end}}
package.loaded["love.timer"]=true;package.loaded["love.filesystem"]=true
package.loaded["lib.i18n"]={L=function(s)return s end,set=function()end}
local root=os.getenv("TEST_ROOT")
local system=os.getenv("TEST_SYSTEM")
local job={name="Synthetic ROM",slug="fixture",mode="rom",rom_system=system,rom_root=root,
 ports_dir=root.."/"..system,tmp_dir=root.."/.r36sromsstore_tmp",
 out_channel="out",in_channel="in",lang="pt-BR",url="https://example.invalid/fixture",
 rom_filename=os.getenv("TEST_FILENAME"),fetch_sh=root.."/fetch.sh",
 expected_size=0,sha256=os.getenv("TEST_SHA"),margin=0}
assert(loadfile("src/threads/install_thread.lua"))(job)
assert(result and result.t==os.getenv("TEST_RESULT"),result and (result.t.." "..tostring(result.code).." "..tostring(result.detail)) or "no result")
if os.getenv("TEST_CODE")~="" then assert(result.code==os.getenv("TEST_CODE"),tostring(result.code)) end
'''
if not Path("/dev/shm").is_dir() or Path("/dev/shm").stat().st_dev==Path("/").stat().st_dev:
    raise RuntimeError("Separate temporary filesystem required for installer integration test")
with tempfile.TemporaryDirectory(prefix="rom-completion-",dir="/dev/shm") as d:
    root=Path(d)
    shell=root/"fetch.sh"
    shell.write_text("""#!/bin/sh
case "$1" in
head) wc -c < "$TEST_FIXTURE"; exit 0 ;;
get)
  printf '%s\\n' "$$" > "$4.owner"
  case "$TEST_STATUS" in
    segmented_promoted|segmented_error)
      printf '1\\n' > "$5.aria2"
      mkdir "$3.accel"
      cp "$TEST_FIXTURE" "$3.accel/payload"
      mv "$3.accel/payload" "$3"
      rmdir "$3.accel"
      ;;
    segmented_unpromoted)
      printf '1\\n' > "$5.aria2"
      mkdir "$3.accel"
      cp "$TEST_FIXTURE" "$3.accel/payload"
      touch "$3.accel/payload.aria2"
      # Progress alone must not allow a staged segmented file to install.
      n=$(wc -c < "$TEST_FIXTURE")
      printf '%sB/%sB(100%%)\\n' "$n" "$n"
      ;;
    partial) head -c 10 "$TEST_FIXTURE" > "$3" ;;
    *) cp "$TEST_FIXTURE" "$3" ;;
  esac
  if [ "$TEST_STATUS" = error ] || [ "$TEST_STATUS" = segmented_error ]; then printf '22\\n' > "$5"; exit 22; fi
  if [ "$TEST_STATUS" = normal ]; then printf '0\\n' > "$5"; exit 0; fi
  # Only kill this test's wrapper, after verifying its exact identifying argv.
  tr '\\000' '\\n' < "/proc/$PPID/cmdline" | grep -Fx r36s-rom-download >/dev/null || exit 99
  kill -KILL "$PPID"
  exit 0 ;;
esac
exit 2
""")
    src=root/"fixture.zip"
    with zipfile.ZipFile(src,"w",compression=zipfile.ZIP_STORED) as z:
        z.writestr("chip.bin",b"CRC_TEST_DATA")
    corrupt=root/"corrupt.zip"
    corrupt.write_bytes(src.read_bytes().replace(b"CRC_TEST_DATA",b"CRC_TEST_FAIL",1))
    raw=root/"raw.gba";raw.write_bytes(b"SYNTHETIC GBA DATA")
    lua=root/"harness.lua";lua.write_text(harness)
    def case(label,fixture,system,filename,status,result,code="",sha=""):
        dest=root/system
        if dest.exists():shutil.rmtree(dest)
        dest.mkdir()
        env=dict(os.environ,TEST_ROOT=str(root),TEST_FIXTURE=str(fixture),TEST_SYSTEM=system,
                 TEST_FILENAME=filename,TEST_STATUS=status,TEST_RESULT=result,TEST_CODE=code,TEST_SHA=sha)
        subprocess.run(["luajit",str(lua)],env=env,cwd=repo,timeout=30,check=True)
        if result=="done":
            assert (dest/filename).read_bytes()==fixture.read_bytes()
        else:
            assert not list(dest.iterdir())
        print("PASS actual installer:",label,flush=True)
    case("normal completion",src,"mame","fixture.zip","normal","done")
    case("missing completion, full CRC-verified ZIP",src,"mame","fixture.zip","missing","done")
    case("missing completion, corrupt same-size ZIP",corrupt,"mame","fixture.zip","missing","error","bad_zip")
    case("explicit HTTP error even with full bytes",src,"mame","fixture.zip","error","error","http_error")
    case("incomplete download without status",src,"mame","fixture.zip","partial","error","net_error")
    case("raw ROM without SHA-256",raw,"gba","fixture.gba","missing","error","net_error")
    case("raw ROM with SHA-256",raw,"gba","fixture.gba","missing","done",sha=hashlib.sha256(raw.read_bytes()).hexdigest())

    case("segmented payload promoted, missing status",src,"mame","fixture.zip","segmented_promoted","done")
    case("segmented payload promoted but corrupt",corrupt,"mame","fixture.zip","segmented_promoted","error","bad_zip")
    case("segmented progress 100% without promotion",src,"mame","fixture.zip","segmented_unpromoted","error","net_error")
    case("segmented explicit HTTP error after promotion",src,"mame","fixture.zip","segmented_error","error","http_error")
