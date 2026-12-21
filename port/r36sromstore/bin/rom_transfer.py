"""Exclusive, resumable transfer for Experimental catalog ROMs only."""
import contextlib
import fcntl
import hashlib
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess as sp
import sys
import time

FETCH = str(Path(__file__).resolve().with_name("fetch.sh"))
UA = "Mozilla/5.0 (R36S-ROM-STORE/Experimental)"
M = 1024 * 1024
TICK = .25
FINAL_IDLE, IDLE = 20, 75


def emit(*args):
    print(*args, flush=True)


def size(path):
    return path.stat().st_size if path.exists() else 0


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as src:
        for block in iter(lambda: src.read(M), b""):
            h.update(block)
    return h.hexdigest()


def profile(total, mem, speed):
    # Same KiB and bytes/s thresholds as PORTS STORE 0.7.2.
    if total >= 128*M and mem >= 393216 and speed >= 2097152:
        return 8
    if total >= 64*M and mem >= 262144 and speed >= 524288:
        return 4
    return 2 if total >= 16*M and mem >= 98304 and speed >= 65536 else 1


def headers(path):
    if not path.exists():
        return {}
    with path.open("rb") as f:
        f.seek(max(0, size(path)-65536))
        last = f.read().decode("latin1").replace("\r", "").split("HTTP/")[-1]
    return {k.lower(): v.strip() for k, v in re.findall(r"^([^:\n]+):([^\n]*)", last, re.M)}


def progress(log, total, prev):
    with log.open("rb") as f:
        f.seek(max(0, size(log)-16384))
        for a, b in re.findall(rb"\[#[\da-fA-F]+\s+(\d+)B?/(\d+)B?\(\d+%\)\s+CN:", f.read()):
            if int(b) == total and int(a) <= total:
                prev = min(total-1, int(a))
    return prev


@contextlib.contextmanager
def exclusive(folder):
    if folder.is_symlink() or folder.parent.is_symlink() or not re.fullmatch(r"exp711_[0-9a-f]{32}", folder.name):
        raise ValueError("unsafe directory")
    folder.mkdir(mode=0o700, exist_ok=True)
    fd = os.open(str(folder), os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for p in folder.iterdir():
            if p.name not in {"identity","single","etag","multi","multi.aria2","multi.aria2__temp"}:
                raise ValueError("unexpected file")
            if p.is_symlink() or not p.is_file() or p.stat().st_nlink != 1:
                raise ValueError("unsafe partial")
        yield fd
    finally:
        os.close(fd)


def clear(folder):
    for p in folder.iterdir():
        p.unlink()


def stop(proc):
    # The shell execs the actual writer. Never release its lock until reaped.
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except sp.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=4)
    return proc.returncode


def monitor(argv, fd, ctrl, data, total, multi=False):
    log = ctrl/"transport.log"
    with log.open("wb") as out:
        proc = sp.Popen(argv, stdout=out, stderr=out, stdin=sp.DEVNULL,
                        pass_fds=(fd,), start_new_session=True)
        prev, changed = -1, time.monotonic()
        try:
            while proc.poll() is None:
                for action in ("cancel", "pause"):
                    if (ctrl/action).exists():
                        stop(proc)
                        return action
                n = progress(log, total, max(0, prev)) if multi else size(data)
                now = time.monotonic()
                if n != prev:
                    prev, changed = n, now
                emit("bytes", n)
                late = total and n*100 >= total*99
                if now-changed >= (FINAL_IDLE if late else IDLE):
                    rc = stop(proc)
                    emit("log", "idle", n, total, rc)
                    return "idle" if rc in (-signal.SIGTERM, -signal.SIGKILL) else rc
                time.sleep(TICK)
            return proc.returncode
        finally:
            stop(proc)


def choose(url, mode, sha, total, ctrl, curl):
    if not (mode != "normal" and sha and total >= 16*M and url.startswith("https://") and curl):
        return 1
    try:
        mem = int(re.search(r"MemAvailable:\s+(\d+)", Path("/proc/meminfo").read_text())[1])
        probe = ctrl/"probe"
        r = sp.run(curl + ["--max-time","5","--max-filesize","262144","-r","0-262143",
                          "-D",str(probe),"-o",os.devnull,"-w","%{http_code} %{size_download} %{speed_download}",
                          "--",url], stdout=sp.PIPE, stderr=sp.DEVNULL, timeout=7)
        code, count, rate = r.stdout.split()
        if r.returncode or code != b"206" or int(count)!=262144 or headers(probe).get("content-range")!="bytes 0-262143/"+str(total):
            return 1
        return {"accelerated":2,"turbo":4}.get(mode,profile(total,mem,float(rate)))
    except (OSError, ValueError, sp.TimeoutExpired, TypeError):
        return 1


def transfer(folder, fd, ctrl, output, url, mode, total, hint, sha, margin):
    if not url.startswith(("https://","http://")):
        return "error invalid_url"
    sha = sha.lower() if re.fullmatch("[a-fA-F0-9]{64}", sha) else ""
    key = hashlib.sha256((url+"\n"+sha+"\n"+str(total)).encode()).hexdigest()
    identity = folder/"identity"
    if not identity.exists() or identity.read_text()!=key:
        clear(folder)
        identity.write_text(key)
    part, multi, control = folder/"single", folder/"multi", folder/"multi.aria2"
    head = ctrl/"headers"
    curl = ["curl","-q","--proto","=https" if url.startswith("https:") else "=http,https",
            "--proto-redir","=https","-fsSL","--connect-timeout","12","--speed-limit","1",
            "--speed-time","30","-A",UA,"-H","Accept-Encoding: identity"] if shutil.which("curl") else None

    def finish(path, recovered=False):
        if (ctrl/"cancel").exists():
            return "cancel"
        if (ctrl/"pause").exists():
            return "paused user"
        os.replace(str(path),str(output))
        return "recovered" if recovered else "ok"

    def space(credit):
        return shutil.disk_usage(folder).free >= max(0,(total or hint)-credit)+margin

    # Never supply a sparse Aria2 file to curl, even when its apparent length matches.
    if (ctrl/"cancel").exists():
        return "cancel"
    if (ctrl/"pause").exists():
        return "paused user"
    if sha and total and not control.exists() and size(multi)==total:
        emit("checking")
        if digest(multi)==sha:
            return finish(multi,True)
        multi.unlink()
    count = 1 if size(part) else choose(url,mode,sha,total,ctrl,curl)
    if count>1 and multi.exists() and not control.exists():
        multi.unlink()
    if count>1 and control.exists() and not multi.exists():
        control.unlink()
    attempts = {8:(8,4,2,1),4:(4,2,1),2:(2,1)}
    for count in attempts.get(count,()):
        if not space(min(total,multi.stat().st_blocks*512) if multi.exists() else 0):
            return "paused no_space"
        emit("log","aria2",count)
        rc = monitor(["sh",FETCH,"rom-aria",url,str(folder),str(count),str(ctrl)],fd,ctrl,multi,total,True)
        emit("log","aria2_exit",rc)
        if rc in ("pause","cancel"):
            return "paused user" if rc=="pause" else "cancel"
        if rc==0 and not control.exists() and size(multi)==total:
            return finish(multi)
        if rc=="idle" and size(multi)==total:
            emit("checking")
            if digest(multi)==sha:
                return finish(multi,True)
        if rc==9:
            return "paused no_space"
        if rc in (3,24,127) or count==1:
            break
        if not control.exists() and multi.exists():
            multi.unlink()
    # Keep any segmented checkpoint until the independent sequential transfer succeeds.
    for attempt in range(3):
        if (ctrl/"cancel").exists():
            return "cancel"
        if (ctrl/"pause").exists():
            return "paused user"
        offset = size(part)
        tag = (folder/"etag").read_text() if (folder/"etag").exists() else ""
        if not re.fullmatch(r'"[!#-~]+"',tag):
            tag = ""
        if offset and sha and (not total or offset==total):
            emit("checking")
            if digest(part)==sha:
                return finish(part,True)
        if offset and (not curl or not (sha or tag) or (total and offset>=total)):
            emit("log","restart_without_safe_range",offset)
            if not space(offset):
                return "paused no_space"
            part.unlink()
            offset = 0
        if not space(offset):
            return "paused no_space"
        emit("log","sequential",attempt+1,offset)
        if curl:
            args = curl + ["-D",str(head),"-o",str(part)]
            if offset:
                args += ["-C",str(offset)]
                if tag:
                    args += ["-H","If-Range: "+tag]
            else:
                (folder/"etag").write_text("")
            args += ["--",url]
        elif shutil.which("wget"):
            args = ["wget","--no-config","--max-redirect=0","-T","30","-t","1","-O",str(part),"--",url]
        else:
            return "error no_curl"
        rc = monitor(args,fd,ctrl,part,total or hint)
        n = size(part)
        emit("log","sequential_exit",rc,n,total)
        h = headers(head)
        if not offset:
            (folder/"etag").write_text(h.get("etag","")[:512])
        if rc=="cancel":
            return "cancel"
        cr = re.fullmatch(r"bytes (\d+)-(\d+)/(\d+)",h.get("content-range",""))
        if offset and n>offset and (not cr or int(cr[1])!=offset or
                                    (rc==0 and (int(cr[2])+1!=n or int(cr[3])!=n)) or
                                    (not sha and h.get("etag")!=tag)):
            part.unlink()
            if rc=="pause":
                return "paused changed"
            continue
        if rc=="pause":
            return "paused user"
        # Only numeric size_bytes / size fields reach hint. Never treat an
        # approximate display size or an almost complete response as success.
        if rc==0 and n and (n==total if total else not hint or n==hint or sha):
            # A normal 206 with a strong validator is a confirmed transport.
            return finish(part)
        if rc=="idle" and n and (n==total or (not total and (sha or n==hint))):
            emit("checking")
            if sha:
                if digest(part)==sha:
                    return finish(part,True)
            elif not offset or tag:
                with part.open("rb") as f:
                    if f.read(8).startswith((b"PK",b"7z\xbc\xaf\x27\x1c",b"Rar!\x1a\x07")):
                        return finish(part,True)
            return "paused unconfirmed"
        if rc==23:
            return "paused no_space"
        if rc in (22,35,51,53,54,58,59,60,77,83,90,91):
            return "paused transport_"+str(rc)
        if rc in (33,36) and offset:
            part.unlink()
    return "paused interrupted"


def main(args):
    folder = Path(args[0])
    if args[1]=="discard" and not folder.exists() and not folder.is_symlink():
        emit("result cancel")
        return
    with exclusive(folder) as fd:
        if args[1]=="discard":
            result = "cancel"
        else:
            ctrl, output, url, mode, total, hint, sha, margin = args[1:]
            result = transfer(folder,fd,Path(ctrl),Path(output),url,mode,int(total),int(hint),sha,int(margin))
        if result in ("ok","cancel","recovered"):
            clear(folder)
            folder.rmdir()
    emit("result",result)


if __name__=="__main__":
    try:
        os.umask(0o077)
        if os.getenv("R36SBR_LD_SET") in ("0","1"):
            os.environ.pop("LD_PRELOAD",None)
            os.environ.pop("LD_LIBRARY_PATH",None)
            if os.getenv("R36SBR_LD_SET")=="1":
                os.environ["LD_LIBRARY_PATH"]=os.getenv("R36SBR_LD_ORIG","")
        main(sys.argv[1:])
    except (OSError, ValueError, sp.SubprocessError) as exc:
        emit("log",type(exc).__name__,getattr(exc,"errno",0))
        emit("result paused unavailable")
        sys.exit(1)
