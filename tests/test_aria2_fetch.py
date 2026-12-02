#!/usr/bin/env python3
"""Offline tests of the actual fetch wrapper; no copyrighted files or network."""
from pathlib import Path
import os
import subprocess
import tempfile

fetch = Path(__file__).resolve().parents[1] / "port/r36sromstore/bin/fetch.sh"
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    bin_dir = root / "bin"
    bin_dir.mkdir()
    aria = bin_dir / "aria2c"
    aria.write_text("""#!/bin/sh
if [ "$1" = --version ]; then exit 0; fi
for arg do
  case "$arg" in
    --dir=*) dir=${arg#--dir=} ;;
    --split=*) split=${arg#--split=} ;;
  esac
done
test -n "$dir" || exit 99
test ! -e "${dir%.accel}" || exit 99
printf '%s' "$split" > "$TEST_TRACE"
printf 'payload' > "$dir/payload"
case "$TEST_SCENARIO" in
  fail) exit 1 ;;
  missing) exit 3 ;;
  incomplete) touch "$dir/payload.aria2"; exit 0 ;;
esac
exit 0
""")
    curl = bin_dir / "curl"
    curl.write_text("""#!/bin/sh
while [ "$#" -gt 0 ]; do
  if [ "$1" = -o ]; then shift; out=$1; fi
  shift
done
test -n "$out" || exit 99
test ! -e "$out" || exit 99
test ! -e "$out.accel" || exit 99
printf 'conventional' > "$out"
""")
    for script in (aria, curl):
        script.chmod(0o755)
    env = dict(os.environ, PATH=str(bin_dir)+":"+os.environ["PATH"])
    for n, scenario, expect, code in [(1,"ok",b"conventional",0),(2,"ok",b"payload",0),(4,"ok",b"payload",0),(4,"fail",b"conventional",0),(2,"incomplete",b"conventional",0),(2,"missing",None,22)]:
        d = root / f"case-{n}-{scenario}"
        d.mkdir()
        out, pid, rc, trace = (d / k for k in ("part","pid","rc","trace"))
        proc = subprocess.run(["sh",str(fetch),"get","https://example.invalid/fixture",str(out),str(pid),str(rc),"0",str(n)],env=dict(env,TEST_SCENARIO=scenario,TEST_TRACE=str(trace)),timeout=15)
        assert proc.returncode == code and rc.read_text().strip() == str(code)
        assert (out.read_bytes() if out.exists() else None) == expect
        if n > 1:
            assert trace.read_text() == str(n)
        else:
            assert not trace.exists()
        print("PASS downloader:",n,scenario,flush=True)
