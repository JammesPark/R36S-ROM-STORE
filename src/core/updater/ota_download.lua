-- Official OTA only. Never trust a byte count or a missing process status.
-- An authenticated manifest's exact length and SHA-256 are mandatory.
local F = require("core.updater.formats")
local I = require("core.updater.integrity")
local M = {}
local q, capture = F.shq, F.capture
local function sh(s) local r=os.execute(s); return r==0 or r==true end
local function regular(p) return sh("test -f "..q(p).." && test ! -L "..q(p)) end
local function size(p)
  local f=io.open(p,"rb")
  if not f then return 0 end
  local n=f:seek("end") or 0; f:close(); return n
end
local function read(p)
  local f=io.open(p,"rb"); if not f then return nil end
  local s=f:read("*a"); f:close(); return s
end
local function stop(pidfile, path)
  local pid=(read(pidfile) or ""):match("^%s*(%d+)%s*$")
  if not pid or tonumber(pid)<=1 then return end
  -- Only signal a live process whose argv contains our unique output filename.
  -- Never signal a stale PID belonging to another application.
  local proc="/proc/"..pid.."/cmdline"
  if sh("tr '\\000' '\\n' < "..q(proc).." 2>/dev/null | grep -Fx -- "..q(path).." >/dev/null 2>&1") then
    sh("kill -TERM "..pid.." 2>/dev/null")
  end
end

function M.run(job, ioenv)
  local OUT, IN = ioenv.out, ioenv.input
  local now, sleep = ioenv.now, ioenv.sleep
  local function phase(p,total) OUT:push({t="phase",phase=p,total=total}) end
  local function progress(n) OUT:push({t="progress",done=n,total=job.size}) end
  local function cancelled() return IN:pop()=="cancel" end
  local function note(s) OUT:push({t="log",detail=s}) end
  local function result(code,detail) return nil,code,detail end
  if type(job.size)~="number" or job.size<=0 or job.size~=math.floor(job.size)
    or type(job.sha256)~="string" or #job.sha256~=64 or not job.sha256:match("^%x+$")
    or type(job.url)~="string" or not job.url:match("^https://") then
    return result("download_hash","invalid official metadata")
  end
  local parent=job.dest:match("^(.*)/[^/]+$")
  if not parent then return result("download_save") end
  local root=capture("mktemp -d "..q(parent.."/.ota-XXXXXX").." 2>/dev/null"):gsub("%s+$","")
  if root=="" or root:sub(1,#parent+6)~=parent.."/.ota-" then return result("download_save","temporary directory") end
  local function clean() sh("rm -rf -- "..q(root)) end
  local function exit(code,detail) clean(); return result(code,detail) end
  local function verify(path,source)
    phase("integrity")
    note("OTA SHA-256: "..source.." ("..tostring(size(path)).." bytes)")
    if cancelled() then return nil,"cancelled" end
    if not regular(path) or size(path)~=job.size then return nil,"download_size" end
    local sum=I.sha256_file(path)
    if cancelled() then return nil,"cancelled" end
    if sum~=job.sha256:lower() then return nil,"download_hash" end
    if F.detect_magic(path)~="zip" then return nil,"format" end
    return true
  end
  local candidate=root.."/verified.part"
  local function save()
    phase("finalize")
    if cancelled() then return exit("cancelled") end
    if not os.rename(candidate,job.dest) then return exit("download_save") end
    note("OTA: verified package saved; installation still requires confirmation")
    clean(); return true
  end
  -- Reuse only a complete, independently verified snapshot, never a partial
  -- untrusted file or a path still being written by a previous downloader.
  for _,path in ipairs({job.dest,job.dest..".part"}) do
    if regular(path) and size(path)==job.size then
      if sh("cp -- "..q(path).." "..q(candidate)) then
        local ok,why=verify(candidate,"local cache")
        if ok then return save() end
        if why=="cancelled" then return exit(why) end
        note("OTA: cached package rejected ("..why..")")
        os.remove(candidate)
      end
    end
  end
  local last_code,last_detail="download","timeout"
  for attempt=1,2 do
    local part=root.."/attempt-"..attempt..".part"
    local rcfile,pidfile=root.."/rc-"..attempt,root.."/pid-"..attempt
    phase("download",job.size)
    note("OTA: attempt "..attempt.." of 2")
    if cancelled() then return exit("cancelled") end
    -- The extra wrapper records exit even if fetch.sh forgets its rc file.
    local command="( sh "..q(job.fetch_sh).." get-ota "..q(job.url).." "..q(part).." "..q(pidfile).." "..q(rcfile).." 600 >/dev/null 2>&1; r=$?; printf '%s\\n' \"$r\" > "..q(rcfile..".wrapper").." ) >/dev/null 2>&1 &"
    if not sh(command) then return exit("download","could not launch") end
    local start=now()
    local last_change,last_bytes,full_since=start,0,nil
    local rc,reason,finishing
    while true do
      if cancelled() then stop(pidfile,part); return exit("cancelled") end
      local n=size(part)
      local t=now()
      if n~=last_bytes then last_bytes,last_change=n,t end
      if n==job.size then
        full_since=full_since or t
        if t-full_since>=1 and not finishing then phase("finalize"); finishing=true end
      else
        full_since=nil
        if finishing then phase("download",job.size); finishing=false end
      end
      progress(n)
      local raw=read(rcfile..".wrapper") or read(rcfile)
      rc=raw and tonumber(raw:match("^%s*(%d+)%s*$"))
      if rc~=nil then reason="exit"; break end
      if n>job.size then reason="oversize"; break end
      if full_since and t-full_since>=15 then reason="missing completion"; break end
      if t-last_change>=90 or t-start>=660 then reason="timeout"; break end
      sleep(0.25)
    end
    local n=size(part)
    note("OTA: "..reason.." rc="..tostring(rc).." bytes="..n.."/"..job.size)
    -- Explicit cancellation and explicit transport/TLS failures must not pass.
    if rc==137 or rc==143 or rc==130 then return exit("cancelled") end
    if reason~="exit" then stop(pidfile,part) end
    if (rc==0 or reason=="missing completion") and n==job.size then
      -- A missing completion may leave a writer alive. Validate a separate
      -- immutable snapshot instead of promoting the downloader's output.
      if not sh("cp -- "..q(part).." "..q(candidate)) then return exit("download_save","snapshot") end
      local ok,why=verify(candidate,reason)
      if ok then return save() end
      return exit(why)
    end
    if rc==0 or reason=="oversize" then return exit("download_size",n.."/"..job.size) end
    last_code,last_detail="download",rc and tostring(rc) or reason
    if rc and rc~=7 and rc~=18 and rc~=28 and rc~=52 and rc~=55 and rc~=56 and rc~=92 then
      return exit(last_code,last_detail)
    end
    os.remove(part)
    if attempt<2 then
      phase("finalize")
      for _=1,8 do if cancelled() then return exit("cancelled") end; sleep(0.25) end
    end
  end
  return exit(last_code,last_detail)
end
return M
