#!/usr/bin/env python3
"""Exercise resume using actual curl against a local HTTP fixture (no external network)."""
import os, pathlib, subprocess, tempfile, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
FETCH=pathlib.Path(__file__).resolve().parents[1]/"port/r36sromstore/bin/fetch.sh"
DATA=b"123456789abcdefg"*64
requests=[]
class Handler(BaseHTTPRequestHandler):
    protocol_version="HTTP/1.0"
    def log_message(self,*args):pass
    def do_GET(self):
        value=self.headers.get("Range")
        requests.append(value)
        if value is None:
            self.send_response(200)
            self.end_headers()
            self.wfile.write(DATA[:128])
        elif value=="bytes=128-":
            self.send_response(206)
            self.send_header("Content-Range",f"bytes 128-{len(DATA)-1}/{len(DATA)}")
            self.send_header("Content-Length",str(len(DATA)-128))
            self.end_headers()
            self.wfile.write(DATA[128:])
        else:
            self.send_error(416)
with ThreadingHTTPServer(("127.0.0.1",0),Handler) as server, tempfile.TemporaryDirectory() as td:
    thread=threading.Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        d=pathlib.Path(td);out=d/"partial";rc=d/"rc";pid=d/"pid"
        env=dict(os.environ,NO_PROXY="127.0.0.1,localhost",no_proxy="127.0.0.1,localhost")
        p=subprocess.run(["sh",str(FETCH),"get",f"http://127.0.0.1:{server.server_port}/data",str(out),str(pid),str(rc),"10","1",str(len(DATA))],env=env,timeout=20)
        assert p.returncode==0 and rc.read_text().strip()=="0",(p.returncode,requests)
        assert out.read_bytes()==DATA, (out.stat().st_size,requests)
        assert requests==[None,"bytes=128-"],requests
    finally:
        server.shutdown();thread.join()
print("PASS real curl range recovery with initially unknown server size")
