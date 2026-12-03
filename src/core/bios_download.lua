-- Bounded completion for BIOS downloads. A byte count is never proof of
-- completion: validate the archive and optional source MD5 before publishing.
local F=require("core.updater.formats")
local M={}
local q=F.shq
local function sh(cmd) local r=os.execute(cmd);return r==0 or r==true end
local function read(p)
  local f=io.open(p,"rb");if not f then return nil end
  local s=f:read("*a");f:close();return s
end
local function size(p)
  local f=io.open(p,"rb");if not f then return 0 end
  local n=f:seek("end") or 0;f:close();return n
end
local function regular(p) return sh("test -f "..q(p).." && test ! -L "..q(p)) end
function M.status(raw)
  return raw and tonumber(raw:match("^%s*(%d+)%s*$")) or nil
end
function M.observe(s,now,n,rc,total)
  if n~=s.bytes then s.bytes=n;s.changed=now end
  if total and n>total then return "oversize" end
  if rc~=nil then return "exit" end
  if total and n==total then
    s.full=s.full or now
    if now-s.full>=15 then return "missing" end
  else s.full=nil end
  if now-s.changed>=120 or now-s.start>=7200 then return "timeout" end
end
function M.run(job,dest,e)
  local dir=F.capture("umask 077; mktemp -d "..q(job.app_bios.."/.bios-dl-XXXXXXXX").." 2>/dev/null"):gsub("%s+$","")
  if dir:sub(1,#job.app_bios+10)~=job.app_bios.."/.bios-dl-" then return nil,"save" end
  local total=tonumber(job.size)
  if total and total<=0 then total=nil end
  local candidate=dir.."/verified.part"
  local function cleanup() sh("rm -rf -- "..q(dir));e.unregister(dir) end
  local function finish(code,detail) cleanup();return nil,code,detail end
  e.register(dir,"tmp")
  local function matching(pidfile,part)
    local pid=(read(pidfile) or ""):match("^%s*(%d+)%s*$")
    if not pid or tonumber(pid)<=1 then return nil end
    if sh("tr '\\000' '\\n' < "..q("/proc/"..pid.."/cmdline").." 2>/dev/null | grep -Fx -- "..q(part).." >/dev/null 2>&1") then return pid end
  end
  local function stop(pidfile,rcfile,part)
    local f=io.open(rcfile..".cancel","w");if f then f:close() end
    for _,p in ipairs({pidfile..".owner",pidfile}) do
      local pid=matching(p,part);if pid then sh("kill -TERM "..pid.." 2>/dev/null") end
    end
    for _=1,20 do
      if not matching(pidfile..".owner",part) and not matching(pidfile,part) then return true end
      e.sleep(.25)
    end
    return false
  end
  local function validate(p)
    if e.cancelled() then return nil,"cancelled" end
    local n=size(p)
    if not regular(p) or n==0 then return nil,"empty" end
    if total and n~=total then return nil,"size" end
    local fmt=F.detect_magic(p)
    if not fmt then return nil,"format" end
    local tool=(job.tools or {})[fmt]
    if not tool then return nil,"no_tool",F.LABEL[fmt] end
    e.phase("verify")
    local md5
    if job.md5 then
      md5=e.hash(p)
      if not md5 or md5:lower()~=tostring(job.md5):lower() then return nil,"md5" end
    end
    local good,why=F.test(tool,p)
    if e.cancelled() then return nil,"cancelled" end
    if not good then
      if fmt=="rar" and tostring(why):lower():find("unsupported method",1,true) then return nil,"rar_codec",tool.name end
      return nil,"integrity"
    end
    return true,nil,nil,n,md5
  end
  local function promote(p)
    local ok,code,detail,n,md5=validate(p)
    if not ok then return nil,code,detail end
    if not os.rename(p,dest) then return nil,"save" end
    cleanup();return true,nil,nil,n,md5
  end
  -- A full old partial may be recovered only from an isolated copy.
  local old=dest..".part"
  if total and regular(old) and size(old)==total and sh("cp -- "..q(old).." "..q(candidate)) then
    local ok,code,detail,n,md5=promote(candidate)
    if ok then return ok,code,detail,n,md5 end
    if code=="cancelled" then return finish(code) end
    os.remove(candidate)
  end
  local last="timeout"
  local previous
  for attempt=1,2 do
    if e.cancelled() then return finish("cancelled") end
    local part=dir.."/attempt-"..attempt..".part"
    if previous and regular(previous) and total and size(previous)>0 and size(previous)<total then
      if not os.rename(previous,part) then return finish("save") end
    end
    local rc,pid=part..".rc",part..".pid"
    e.phase("download",total)
    local command="( sh "..q(job.fetch_sh).." get "..q(job.url).." "..q(part).." "..q(pid).." "..q(rc).." 3600 >/dev/null 2>&1; r=$?; printf '%s\\n' \"$r\" > "..q(rc..".wrapper.tmp").." && mv -f "..q(rc..".wrapper.tmp").." "..q(rc..".wrapper").." ) >/dev/null 2>&1 &"
    if not sh(command) then return finish("download","launch") end
    local start=e.now()
    local state={start=start,changed=start,bytes=0}
    local status,reason,n
    while true do
      if e.cancelled() then
        if not stop(pid,rc,part) then return nil,"cancelled" end
        return finish("cancelled")
      end
      n=size(part);status=M.status(read(rc..".wrapper")) or M.status(read(rc))
      reason=M.observe(state,e.now(),n,status,total)
      e.progress(n,total)
      if reason then break end
      e.sleep(.25)
    end
    e.note("completion="..reason.." rc="..tostring(status).." bytes="..n.."/"..tostring(total))
    if status==130 or status==137 or status==143 then return finish("cancelled") end
    if reason~="exit" and not stop(pid,rc,part) then return nil,"download","writer still active" end
    if reason=="oversize" then return finish("size") end
    if status==0 or (reason=="missing" and total and n==total) then
      -- A new private attempt with a confirmed exit has no active writer.
      if not os.rename(part,candidate) then return finish("save") end
      local ok,code,detail,got,md5=promote(candidate)
      if ok then return ok,code,detail,got,md5 end
      return finish(code,detail)
    end
    last=status and tostring(status) or reason
    if status and status~=5 and status~=6 and status~=7 and status~=18 and status~=28 and status~=52 and status~=55 and status~=56 then return finish("download",last) end
    previous=part
  end
  return finish("download",last)
end
return M
