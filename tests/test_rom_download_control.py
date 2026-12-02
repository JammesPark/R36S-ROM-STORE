#!/usr/bin/env python3
import pathlib, subprocess, tempfile, os, re
root=pathlib.Path(__file__).resolve().parents[1]
src=(root/"src/threads/install_thread.lua").read_text()
assert 'mktemp -d /tmp/r36s-rom-download.' in src
# Preserve exact NUL-delimited argv matching for both downloader types.
assert r'local args = "\0" .. argv .. "\0"' in src
assert r'args:find("\0" .. PART .. "\0", 1, true)' in src
assert r'args:find("\0--dir=" .. PART .. ".accel\0", 1, true)' in src
# Exercise the actual PID ownership function, not only its source spelling.
owner=re.search(r'(local function live_pid\(path\).*?)\n  local function stop_download',src,re.S).group(1)
harness=r'''
local PART="/tmp/SD with spaces/download.zip.part"
local pidtext, cmdline
local function read_all(path)
  if path=="pid" then return pidtext end
  if path=="/proc/4242/cmdline" then return cmdline end
end
''' + owner + r'''
pidtext="4242\n"
cmdline="curl\0-o\0"..PART.."\0"
assert(live_pid("pid")=="4242")
cmdline="aria2c\0--dir="..PART..".accel\0--out=payload\0"
assert(live_pid("pid")=="4242")
cmdline="curl\0-o\0"..PART..".unrelated\0"
assert(live_pid("pid")==nil)
cmdline="aria2c\0--dir="..PART..".accel.other\0"
assert(live_pid("pid")==nil)
cmdline="unrelated\0prefix"..PART.."\0"
assert(live_pid("pid")==nil)
pidtext="1"
assert(live_pid("pid")==nil)
pidtext="invalid"
assert(live_pid("pid")==nil)
'''
subprocess.run(["luajit","-"],input=harness,text=True,check=True,timeout=10)
wrapper=re.search(r'local wrapper_script=\[\[(.*?)\]\]',src,re.S).group(1)
with tempfile.TemporaryDirectory(prefix="rom control ") as tmp:
    d=pathlib.Path(tmp)
    fetch=root/"port/r36sromstore/bin/fetch.sh"
    fake=d/"curl"
    fake.write_text("""#!/bin/sh
out=""
while [ "$#" -gt 0 ]; do
    if [ "$1" = -o ]; then shift; out="$1"; fi
    shift
done
printf abc > "$out"
exit "$FAKE_RC"
""")
    fake.chmod(0o755)
    env=dict(os.environ,PATH=str(d)+":"+os.environ["PATH"])
    part=d/"SD with spaces"/"download.zip.part"
    ctrl=d/"control";ctrl.mkdir()
    pid=ctrl/"pid";rc=ctrl/"rc";wr=ctrl/"wrapper"
    for code in (0,22):
        for p in (part,pid,rc,wr):
            if p.exists():p.unlink()
        argv=["sh","-c",wrapper,"r36s-rom-download",str(fetch),"https://example.invalid/file",str(part),str(pid),str(rc),str(wr),"1"]
        proc=subprocess.run(argv,env=dict(env,FAKE_RC=str(code)),timeout=10)
        assert proc.returncode==code
        assert rc.read_text().strip()==wr.read_text().strip()==str(code)
        assert part.read_bytes()==b"abc"
        assert int((ctrl/"pid.owner").read_text())>1
print("ROM download control: independent status, real owner PID, nonzero status preserved")
