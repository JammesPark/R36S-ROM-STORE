-- Cooperative CPU work on the main Lua state; publication stays atomic.
local M={queue={},running=nil}
function M.checkpoint(i)
  if M.running and coroutine.running()==M.running and (i or 0)%64==0 and love.timer.getTime()>=M.deadline then coroutine.yield() end
end
function M.start(fn,done)
  local j={co=coroutine.create(fn),done=done}
  M.queue[#M.queue+1]=j
  return j
end
function M.run(fn,done)
  if M.enabled then return M.start(fn,done) end
  local ok,a,b,c=pcall(fn)
  if done then done(ok,a,b,c) elseif not ok then error(a) end
end
function M.update(budget)
  local j=M.queue[1];if not j then return end
  M.deadline=love.timer.getTime()+(budget or 0.004)
  M.running=j.co
  local ok,a,b,c=coroutine.resume(j.co)
  M.running=nil
  if not ok or coroutine.status(j.co)=="dead" then
    table.remove(M.queue,1)
    if j.done then
      local good,err=pcall(j.done,ok,a,b,c)
      if not good then require("lib.util").log("frame job callback:",err) end
    elseif not ok then require("lib.util").log("frame job:",a) end
  end
end
return M
