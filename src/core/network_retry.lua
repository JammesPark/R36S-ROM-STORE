-- Retry only transport failures. An IP address does not prove DNS or Internet
-- availability. Do not modify the resolver, weaken HTTPS, or retry auth errors.
local M={}
local transient={[5]=true,[6]=true,[7]=true,[18]=true,[28]=true,[52]=true,[55]=true,[56]=true}
local delays={5,15,30,60}
function M.retryable(reason)
  local seen=false
  for code in tostring(reason or ""):gmatch("rc=(%d+)%f[%D]") do
    if not transient[tonumber(code)] then return false end
    seen=true
  end
  return seen
end
function M.reset(r)
  r.count=0;r.at=nil
end
function M.new() return {count=0} end
-- Call periodically with monotonic time. A dispatched attempt consumes one
-- slot even if it fails immediately. While busy, never dispatch another one.
function M.due(r,now,connected,state,reason)
  if not connected or state=="ok" then M.reset(r);return false end
  if state~="failed" or not M.retryable(reason) then r.at=nil;return false end
  local delay=delays[(r.count or 0)+1]
  if not delay then return false end
  if not r.at then r.at=now+delay;return false end
  if now<r.at then return false end
  r.at=nil;r.count=(r.count or 0)+1
  return true
end
return M
