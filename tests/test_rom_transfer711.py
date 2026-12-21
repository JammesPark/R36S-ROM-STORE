"""No external network. Real curl, loopback Range server and controlled Aria2 exits."""
import contextlib
import hashlib
import http.server
import io
import os
from pathlib import Path
import sys
import tempfile
import threading
import time
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"port/r36sromstore/bin"))
import rom_transfer as t

t.TICK=.015
t.FINAL_IDLE=.18
data=bytes(range(256))*4096
sha=hashlib.sha256(data).hexdigest()
seen=[]

class Server(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass
    def do_GET(self):
        offset=int(self.headers.get("Range","bytes=0-")[6:-1])
        seen.append((offset,self.headers.get("If-Range")))
        self.send_response(206 if offset else 200)
        self.send_header("ETag",'"v1"')
        if offset:
            self.send_header("Content-Range","bytes %d-%d/%d"%(offset,len(data)-1,len(data)))
        if self.path not in ("/stall","/short"):
            self.send_header("Content-Length",str(len(data)-offset))
        self.end_headers()
        try:
            if self.path=="/short":
                self.wfile.write(data[:-100])
                return
            for i in range(offset,len(data),32768):
                self.wfile.write(data[i:i+32768])
                if self.path=="/slow" and not offset:
                    time.sleep(.015)
            if self.path=="/stall":
                time.sleep(.7)
        except OSError:
            pass

assert [t.profile(n*t.M,m,r) for n,m,r in [(16,98304,65536),(64,262144,524288),(128,393216,2097152),(128,1000,3000000)]]==[2,4,8,1]
server=http.server.ThreadingHTTPServer(("127.0.0.1",0),Server)
threading.Thread(target=server.serve_forever,daemon=True).start()
url="http://127.0.0.1:%d"%server.server_port
with tempfile.TemporaryDirectory(prefix="rom test ") as tmp:
    root=Path(tmp)
    folder=root/("exp711_"+"a"*32)
    ctrl=root/"ctrl";ctrl.mkdir()
    dest=root/"ready"
    def run(path,checksum="",size=len(data)):
        stream=io.StringIO()
        with contextlib.redirect_stdout(stream):
            t.main([str(folder),str(ctrl),str(dest),url+path,"auto",str(size),str(len(data)),checksum,"0"])
        assert url not in stream.getvalue()
        return stream.getvalue().splitlines()[-1]
    threading.Timer(.12,(ctrl/"pause").touch).start()
    assert run("/slow")=="result paused user"
    n=t.size(folder/"single")
    assert 0<n<len(data) and not dest.exists(),n
    (ctrl/"pause").unlink()
    assert run("/slow")=="result ok"
    assert seen[-1]==(n,'"v1"') and dest.read_bytes()==data
    dest.unlink()
    assert run("/short",size=0)=="result paused interrupted" and not dest.exists()
    assert run("/stall")=="result paused unconfirmed" and not dest.exists()
    assert run("/stall",sha)=="result recovered" and dest.read_bytes()==data
    dest.unlink()
    assert run("/stall","0"*64)=="result paused unconfirmed" and not dest.exists()
    (ctrl/"cancel").touch()
    assert run("/slow")=="result cancel" and not folder.exists()
    (ctrl/"cancel").unlink()
    with t.exclusive(folder):
        try:
            with t.exclusive(folder):
                raise AssertionError("second writer admitted")
        except BlockingIOError:
            pass
    outside=root/"outside";outside.write_text("keep")
    (folder/"multi").symlink_to(outside)
    try:
        with t.exclusive(folder):
            raise AssertionError("link admitted")
    except ValueError:
        pass
    (folder/"multi").unlink()
    assert outside.read_text()=="keep"
    fake=root/"aria2c"
    fake.write_text("""#!/bin/sh
[ "$1" != --version ] || exit 0
for arg in "$@"; do
 case "$arg" in --split=*) echo "${arg#*=}" >> "$TRACE";; --dir=*) d=${arg#*=};; esac
done
printf incomplete > "$d/multi"
touch "$d/multi.aria2"
exit 1
""")
    fake.chmod(0o755)
    with patch.dict(os.environ,PATH=str(root)+":"+os.environ["PATH"],TRACE=str(root/"trace")),patch.object(t,"choose",return_value=8):
        with patch.object(t,"FETCH",str(root/"test.sh")):
            (root/"test.sh").write_text((Path(__file__).resolve().parents[1]/"port/r36sromstore/bin/fetch.sh").read_text().replace('case "$URL" in https://*) ;; *) exit 60 ;; esac','true'))
            assert run("/file",sha)=="result ok"
    assert (root/"trace").read_text().split()==["8","4","2","1"]
    assert dest.read_bytes()==data and seen[-1][0]==0
server.shutdown()
print("PASS ROM 0.7.11: profiles, lock, resume, cancellation, 99%, integrity, fallback")
