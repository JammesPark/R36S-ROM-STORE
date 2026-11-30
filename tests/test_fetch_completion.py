#!/usr/bin/env python3
import os, pathlib, subprocess, tempfile, time
root=pathlib.Path(__file__).resolve().parents[1]
fetch=root/"port/r36sromstore/bin/fetch.sh"
with tempfile.TemporaryDirectory() as tmp:
    d=pathlib.Path(tmp); fake=d/"curl"
    fake.write_text("""#!/bin/sh
out=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = -o ]; then shift; out="$1"; fi
  shift
done
printf abc > "$out"
if [ "$STALL" = 1 ]; then exec sleep 120; fi
exit 0
""")
    fake.chmod(0o755)
    env=dict(os.environ,PATH=str(d)+":"+os.environ["PATH"],STALL="0")
    args=["sh",str(fetch),"get","https://example.invalid/file",str(d/"part"),str(d/"pid"),str(d/"rc")]
    subprocess.run(args,env=env,check=True,timeout=5)
    assert (d/"part").read_bytes()==b"abc" and (d/"rc").read_text().strip()=="0"
    proc=subprocess.Popen(args,env=dict(env,STALL="1"))
    try:
        for _ in range(100):
            if (d/"pid").exists(): break
            time.sleep(.02)
        assert (d/"pid").exists()
        assert int((d/"pid.owner").read_text())==proc.pid
        proc.terminate()
        assert proc.wait(timeout=5)==143
        assert (d/"rc").read_text().strip()=="143"
    finally:
        if proc.poll() is None: proc.kill();proc.wait()
print("fetch completion ok")
