#!/usr/bin/env python3
"""Mock split ROCKNIX control/runtime layout; no firmware files modified."""
import os, pathlib, subprocess, tempfile
src=(pathlib.Path(__file__).resolve().parents[1]/"port/R36S ROM STORE.sh").read_text()
start=src.index("r36s_find_pm_control() {")
end=src.index("R36S_PM_CONTROL=$(r36s_find_pm_control",start)
discovery=src[start:end]
helper=src[src.index("# BEGIN R36S runtime compatibility"):src.index("# END R36S runtime compatibility")]
with tempfile.TemporaryDirectory() as td:
    root=pathlib.Path(td)
    config=root/"config";config.mkdir()
    (config/"control.txt").write_text("# mock configuration")
    ports=root/"ports";runtime=ports/"runtimes/love_11.5";runtime.mkdir(parents=True)
    (runtime/"love.txt").write_text('LOVE_BINARY="$controlfolder/runtimes/love_11.5/love.aarch64"\nLOVE_GPTK=love.aarch64\n')
    binary=runtime/"love.aarch64";binary.write_text('#!/bin/bash\necho "LOVE 11.5"\n');binary.chmod(0o755)
    env=dict(os.environ, CFWDUMMY="1", CFW_NAME="ROCKNIX", HAS_PM="1", DEVICE_ARCH="aarch64", BR_LD_ORIG="", controlfolder=str(config), GAMEDIR=str(root/"game"), CONFIG=str(config), PORTS=str(ports))
    cmd=discovery+helper+'''
R36S_PM_CANDIDATES=("$CONFIG" "$PORTS")
test "$(r36s_find_pm_control "$PORTS" "$CONFIG")" = "$CONFIG" || exit 1
test "$(r36s_find_pm_runtime "$CONFIG" "$PORTS")" = "$PORTS" || exit 1
r36s_select_love && test "$R36S_LOVE_BINARY" = "$PORTS/runtimes/love_11.5/love.aarch64"
'''
    subprocess.run(["bash","-c",cmd],env=env,check=True)
    (runtime/"love.txt").unlink()
    subprocess.run(["bash","-c",discovery+'\n! r36s_find_pm_runtime "$CONFIG" "$PORTS"'],env=env,check=True)
print("PASS ROCKNIX split configuration and runtime discovery")
