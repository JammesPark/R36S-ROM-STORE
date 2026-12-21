"""Synthetic fixtures only; no live malware or external services."""
import argparse, importlib.util, pathlib, tempfile, zipfile, io
p=pathlib.Path(__file__).resolve().parents[1]/"src/threads/rom_install.py"
spec=importlib.util.spec_from_file_location("rominstall",p)
r=importlib.util.module_from_spec(spec);spec.loader.exec_module(r)
marker=b"EICAR-STANDARD-ANTIVIRUS-"+b"TEST-FILE"
def check(fmt,system,name,payload,expected=None):
    with tempfile.TemporaryDirectory() as d:
        root=pathlib.Path(d);src=root/"download";dest=root/"dest";dest.mkdir()
        if isinstance(payload,dict):
            with zipfile.ZipFile(src,"w",zipfile.ZIP_DEFLATED) as z:
                for k,v in payload.items():z.writestr(k,v)
        else:src.write_bytes(payload)
        r.validate_root=lambda *args:root
        a=argparse.Namespace(source=str(src),dest=str(dest),stage=str(root/"stage"),system=system,filename=name,slug="test",format=fmt,cancel=str(root/"cancel"),margin=0,sevenzip="")
        try:r.run(a)
        except r.RomError as e:
            assert e.code==expected,(e.code,expected)
            assert not list(dest.iterdir())
        else:
            assert expected is None and list(dest.iterdir())
check("rom_direct","gba","game.gba",b"legitimate data")
check("rom_direct","gba","game.gba",b"x"*(4096-5)+marker,"shield_blocked")
check("rom_direct","gba","game.gba",b"x"*(4096+r.CHUNK-5)+marker,"shield_blocked")
check("zip","gba","game.zip",{"game.gba":marker},"shield_blocked")
check("zip","mame","game.zip",{"chip.bin":marker},"shield_blocked")
check("zip","mame","game.zip",{"chip.bin":b"ordinary arcade data"})
old=r.MAX_MEMBER
r.MAX_MEMBER=16
check("zip","gba","game.zip",{"game.gba":b"x"*17},"shield_limit")
check("zip","mame","game.zip",{"chip.bin":b"x"*17},"shield_limit")
r.MAX_MEMBER=old
print("ROM Shield: direct ROM, ZIP, retained arcade ZIP, chunk boundary, expansion limit OK")
