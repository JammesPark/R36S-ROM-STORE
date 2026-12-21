local M={state="idle",next_attempt=0}
local function refresh_time()
 local raw=love.filesystem.read("shield_refresh_at.txt")
 M.last_time=tonumber(raw) or 0
 return M.last_time
end
function M.start(force)
 if M.thread then return false end
 local now=os.time()
 local last=M.last_time or refresh_time()
 if not force and (now<M.next_attempt or (last>0 and now>=last and now-last<86400)) then return false end
 M.next_attempt=now+21600
 local ch=love.thread.getChannel("rom_shield_refresh");ch:clear()
 M.thread=love.thread.newThread("threads/shield_refresh.lua")
 M.state="running";M.thread:start()
 return true
end
function M.update(connected,allow)
 if M.thread then
  local r=love.thread.getChannel("rom_shield_refresh"):pop()
  if r or M.thread:getError() or not M.thread:isRunning() then
   M.thread=nil;M.state=r and r.ok and (r.failed>0 and "partial" or "ok") or "failed"
   refresh_time()
   M.generation=(M.generation or 0)+1
  end
 elseif connected and allow then M.start(false) end
end
function M.last()
 local t=M.last_time or refresh_time()
 return t>0 and os.date("%Y-%m-%d %H:%M",t) or "-"
end
return M
