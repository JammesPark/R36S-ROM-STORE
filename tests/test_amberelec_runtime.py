#!/usr/bin/env python3
"""Exercise runtime choice with fake executables; no real firmware or system mutation."""
import hashlib, os, pathlib, subprocess, tempfile
root = pathlib.Path(__file__).resolve().parents[1]
launcher = next((root / "port").glob("R36S*STORE*.sh"))
src = launcher.read_text()
a = src.index("# BEGIN R36S runtime compatibility")
b = src.index("# END R36S runtime compatibility")
helper = src[a:b]
subprocess.run(["bash", "-n", str(launcher)], check=True)
with tempfile.TemporaryDirectory() as tmp:
    t = pathlib.Path(tmp)
    pm = t / "pm"
    runtime = pm / "runtimes/love_11.5"
    runtime.mkdir(parents=True)
    (runtime / "libs.aarch64").mkdir()
    game = t / "game"
    compat = game / "runtime-compat/aarch64"
    compat.mkdir(parents=True)
    codec_files = ("libtheoradec.so.1", "libogg.so.0")
    for name in codec_files:
        (compat / name).write_bytes(name.encode())
    (compat / "SHA256SUMS.txt").write_text("".join(hashlib.sha256((compat / n).read_bytes()).hexdigest()+"  "+n+"\n" for n in codec_files))
    (runtime / "love.txt").write_text('LOVE_BINARY="$controlfolder/runtimes/love_11.5/love.aarch64"\nLOVE_GPTK=love.aarch64\n')
    exe = runtime / "love.aarch64"
    exe.write_text('#!/bin/bash\ncase "$LD_LIBRARY_PATH" in *runtime-compat/aarch64*) echo "LOVE 11.5"; exit 0;; esac\necho "libtheoradec.so.1: not found"; exit 127\n')
    exe.chmod(0o755)
    env = dict(os.environ, controlfolder=str(pm), GAMEDIR=str(game), HAS_PM="1", DEVICE_ARCH="aarch64", BR_LD_ORIG="", CFW_NAME="AmberELEC")
    # No host love executable may accidentally satisfy the test.
    cmd = helper + '\ncommand() { if [ "$1 $2" = "-v love" ]; then return 1; fi; builtin command "$@"; }\nr36s_select_love && test "$R36S_LOVE_BINARY" = "$controlfolder/runtimes/love_11.5/love.aarch64"\n'
    subprocess.run(["bash", "-c", cmd], env=env, check=True)
    # Simulate the missing codec from the physical log.
    fakebin = t / "fakebin"
    fakebin.mkdir()
    ldd = fakebin / "ldd"
    ldd.write_text('#!/bin/sh\ncase "$LD_LIBRARY_PATH" in *runtime-compat/aarch64*) echo "libtheoradec.so.1 => /validated/libtheoradec.so.1";; *) echo " libtheoradec.so.1 => not found";; esac\n')
    ldd.chmod(0o755)
    exe.write_text('#!/bin/bash\ncase "$LD_LIBRARY_PATH" in *runtime-compat/aarch64*) echo "LOVE 11.5"; exit 0;; esac\necho "UNEXPECTED PRIMARY EXECUTION"; exit 127\n')
    checked = subprocess.run(["bash","-c",cmd], env=dict(env,PATH=str(fakebin)+":"+env["PATH"]), check=True, capture_output=True, text=True)
    assert "Skipping failed version probe" in checked.stdout
    assert "UNEXPECTED PRIMARY EXECUTION" not in checked.stdout
    assert "Version probe rc=0" in checked.stdout
    (compat / codec_files[0]).write_bytes(b"corrupted")
    subprocess.run(["bash", "-c", helper + '\ncommand() { if [ "$1 $2" = "-v love" ]; then return 1; fi; builtin command "$@"; }\n! r36s_select_love\n'], env=env, check=True)
    (compat / codec_files[0]).write_bytes(codec_files[0].encode())
    env["CFW_NAME"] = "ArkOS"
    subprocess.run(["bash", "-c", helper + '\ncommand() { if [ "$1 $2" = "-v love" ]; then return 1; fi; builtin command "$@"; }\n! r36s_select_love\n'], env=env, check=True)
    exe.write_text('#!/bin/bash\necho "LOVE 11.5"\n')
    subprocess.run(["bash", "-c", helper + '\nr36s_select_love && [[ "$R36S_LIBPATH" != *runtime-compat* ]] && [[ "$R36S_LIBPATH" != *::* ]]'], env=env, check=True)
print("PASS: runtime selection, AmberELEC-only fallback, fail closed, existing working runtime")
