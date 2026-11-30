#!/usr/bin/env python3
import pathlib, subprocess, tempfile, os, re
root=pathlib.Path(__file__).resolve().parents[1]
src=(root/"src/threads/install_thread.lua").read_text()
assert 'mktemp -d /tmp/r36s-rom-download.' in src
assert r'("\0" .. argv .. "\0"):find("\0" .. PART .. "\0", 1, true)' in src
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
        argv=["sh","-c",wrapper,"r36s-rom-download",str(fetch),"https://example.invalid/file",str(part),str(pid),str(rc),str(wr)]
        proc=subprocess.run(argv,env=dict(env,FAKE_RC=str(code)),timeout=10)
        assert proc.returncode==code
        assert rc.read_text().strip()==wr.read_text().strip()==str(code)
        assert part.read_bytes()==b"abc"
        assert int((ctrl/"pid.owner").read_text())>1
print("ROM download control: independent status, real owner PID, nonzero status preserved")
