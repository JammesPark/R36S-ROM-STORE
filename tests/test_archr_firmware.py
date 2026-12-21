#!/usr/bin/env python3
"""Exercise the real firmware detector against isolated rootfs fixtures."""
import os
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
LUA = r'''
package.path="src/?.lua;src/?/init.lua;"..package.path
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded["lib.util"]={
 trim=function(s)return (s:gsub("^%s+",""):gsub("%s+$",""))end,
 shq=function(s)return "'"..s:gsub("'","'\\''").."'" end,
 exec_ok=function(cmd)local r=os.execute(cmd);return r==0 or r==true end,
 capture=function(cmd)local p=assert(io.popen(cmd));local s=p:read("*a");p:close();return s end
}
local D=require("core.osdetect")
local result=D.detect()
assert((result.id or "")==os.getenv("WANT_ID"),tostring(result.id))
assert((result.version or "")==os.getenv("WANT_VERSION"),tostring(result.version))
assert(result.confirmed==(os.getenv("CONFIRMED")=="1"))
if result.id=="archr" then
 assert(result.name=="ArchR")
 assert(#result.evidence==(result.confirmed and 2 or 1))
end
'''
cases = [
 ("official", 'NAME="ArchR"\nID="archr"\nID_LIKE="arch"\nVERSION_ID="20261205"\nARCHR_RELEASE="3.1.2"\n', ["/etc/archr-release"], "archr", "20261205", True),
 ("older", 'NAME="ArchR"\nID=archr\nOS_VERSION="20261105"\n', ["/usr/lib/systemd/system/archr-launcher-session.service"], "archr", "20261105", True),
 ("identity_only", 'NAME="ArchR"\nID=archr\nVERSION_ID=20261205\n', [], "archr", "20261205", False),
 ("unknown_version", 'NAME="ArchR"\nID=archr\n', ["/etc/archr-release"], "archr", "", True),
 ("generic_arch", 'NAME="Arch Linux"\nID=arch\nID_LIKE=arch\n', ["/etc/arch-release"], "", "", False),
 ("similar_name", 'NAME="ArchR derivative"\nID=archr-other\n', ["/etc/archr-release"], "", "", False),
 ("marker_only", 'NAME="Other"\nID=other\n', ["/etc/archr-release"], "", "", False),
 ("rocknix", 'NAME="ROCKNIX"\nID=rocknix\nVERSION_ID=20261001\n', ["/storage/roms/fixture"], "rocknix", "20261001", True),
 ("amberelec", 'NAME="AmberELEC"\nID=amberelec\nVERSION_ID=20261019\n', ["/storage/roms/fixture"], "amberelec", "20261019", True),
]
with tempfile.TemporaryDirectory() as directory:
    for name, osr, markers, identity, version, confirmed in cases:
        root = pathlib.Path(directory) / name
        (root / "etc").mkdir(parents=True)
        (root / "etc/os-release").write_text(osr)
        for marker in markers:
            target=root / marker.lstrip("/")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.touch()
        subprocess.run(["luajit","-"],input=LUA,text=True,check=True,cwd=ROOT,
          env=dict(os.environ,R36SBR_ROOTFS=str(root),WANT_ID=identity,WANT_VERSION=version,CONFIRMED=str(int(confirmed))),timeout=10)
print("ArchR firmware: official/older image, unknown version, confidence, unrelated Arch, ROCKNIX and AmberELEC OK")
