import pathlib,subprocess,sys,importlib.util,io,contextlib,tempfile
p=pathlib.Path(__file__).resolve().parents[1]/"src/threads/rom_install.py"
spec=importlib.util.spec_from_file_location("shield",p)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
with tempfile.TemporaryDirectory() as t, contextlib.redirect_stdout(io.StringIO()) as out:
 m.shield_begin()
 m.scan_stream(io.BytesIO(b"ordinary data"),str(pathlib.Path(t)/"cancel"),progress=True)
 m.shield_event("clear")
 lines=out.getvalue().splitlines()
 assert lines[0].startswith("SHIELD|scanning|0|0|")
 assert lines[-1].startswith("SHIELD|clear|1|13|")
r=subprocess.run([sys.executable,str(p),"--shield-self-test"],capture_output=True,text=True,check=True)
assert r.stdout.strip()=="ROM_SHIELD_SELF_TEST_OK"
print("ROM Shield explicit scan protocol and self test: OK")
