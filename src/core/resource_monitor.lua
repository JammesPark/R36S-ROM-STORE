-- Lightweight local-only measurements; no process spawning or telemetry.
local M={data={},last=-math.huge}
local function read(path)
  local f=io.open(path,"r")
  if not f then return "" end
  local s=f:read("*a") or "";f:close();return s
end
function M.parse(cpu,mem,status,prev)
  local line=(cpu or ""):match("^cpu%s+([^\n]+)") or ""
  local values={}
  for n in line:gmatch("%d+") do values[#values+1]=tonumber(n) end
  local total,idle=0,(values[4] or 0)+(values[5] or 0)
  for i=1,math.min(8,#values) do total=total+values[i] end
  local d={}
  if #values>=4 and prev and total>prev.total and idle>=prev.idle then
    d.cpu=math.max(0,math.min(100,math.floor(100*(1-(idle-prev.idle)/(total-prev.total))+.5)))
  end
  local function mb(s,key)
    local n=tonumber((s or ""):match(key..":%s*(%d+)%s+kB"))
    return n and math.floor(n/1024+.5) or nil
  end
  d.rss_mb=mb(status,"VmRSS");d.available_mb=mb(mem,"MemAvailable");d.total_mb=mb(mem,"MemTotal");d.swap_free_mb=mb(mem,"SwapFree");d.peak_mb=mb(status,"VmHWM")
  return d,#values>=4 and {total=total,idle=idle} or nil
end
function M.update()
  local now=love.timer.getTime()
  if now-M.last<5 then return end
  M.last=now
  M.data,M.prev=M.parse(read("/proc/stat"),read("/proc/meminfo"),read("/proc/self/status"),M.prev)
end
function M.snapshot() return M.data end
function M.low_memory() return M.data.available_mb~=nil and M.data.available_mb<64 end
return M
