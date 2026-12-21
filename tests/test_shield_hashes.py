import importlib.util, pathlib, tempfile, hashlib, io
p=pathlib.Path(__file__).resolve().parents[1]/"src/threads/rom_install.py"
spec=importlib.util.spec_from_file_location("shield",p)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
with tempfile.TemporaryDirectory() as td:
 root=pathlib.Path(td);db=root/"hashes";cancel=str(root/"cancel")
 digest=hashlib.sha256(b"harmless synthetic fixture").hexdigest()
 db.write_text(digest+"\n")
 m.HASH_DB=m.load_hash_db(db)
 try:
  m.scan_stream(io.BytesIO(b"harmless synthetic fixture"),cancel)
 except m.RomError as exc:
  assert exc.code=="shield_blocked" and "SHA-256" in exc.msg
 else: raise AssertionError("hash match missed")
 assert m.scan_stream(io.BytesIO(b"ordinary data"),cancel)==13
 db.write_text("invalid html")
 try: m.load_hash_db(db)
 except m.RomError as exc: assert exc.code=="shield_scan"
 else: raise AssertionError("invalid database accepted")
print("SHA-256 offline exact-match and malformed database tests OK")
