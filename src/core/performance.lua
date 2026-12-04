-- Local adaptive limits. No hardware or system settings are changed.
local P={mode="auto",effective="balanced",bad=0,good=0,last=0,frames=0,elapsed=0,stalls=0}
local modes={"auto","light","balanced","high"}
local profiles={light={fps=30,covers=12,mb=12,decode=1,animations=false,gc=96},balanced={fps=45,covers=24,mb=24,decode=1,animations=true,gc=48},high={fps=60,covers=48,mb=48,decode=2,animations=true,gc=32}}
local labels={auto="Automático",light="Leve",balanced="Equilibrado",high="Alto desempenho"}
function P.init()
  local v=require("core.prefs").get("performance")
  if labels[v] then P.mode=v end
  P.effective=P.mode=="auto" and "balanced" or P.mode
end
function P.set(v)
  if not labels[v] then return false end
  P.mode=v; P.effective=v=="auto" and "balanced" or v
  P.bad,P.good=0,0
  require("core.prefs").set("performance",v)
  return true
end
function P.step(dir,wrap)
  local i=1
  for k,v in ipairs(modes) do if v==P.mode then i=k end end
  i=wrap and ((i-1+dir)%#modes+1) or math.max(1,math.min(#modes,i+dir))
  return P.set(modes[i])
end
function P.label(v) return labels[v or P.mode] or labels.auto end
function P.profile() return profiles[P.effective] or profiles.balanced end
-- Startup has no interactive controls: let essential jobs use larger slices.
-- Normal mode preserves roughly the same CPU time per second at every FPS cap.
function P.work_budget(boot,fps)
  if boot then return 0.040 end
  return 0.004*60/math.max(20,math.min(60,fps or P.profile().fps))
end
function P.observe(d,fps)
  if P.mode~="auto" then return end
  d=d or {}
  local low=(d.available_mb and d.available_mb<96) or (d.total_mb and d.total_mb<512)
  local slow=fps and fps<P.profile().fps*0.78
  if low or slow then P.bad=P.bad+1;P.good=0
  else P.bad=0;P.good=P.good+1 end
  if low or P.bad>=2 then
    P.effective=P.effective=="high" and not low and "balanced" or "light";P.bad=0
  elseif P.good>=6 and d.available_mb and d.available_mb>=192 and d.total_mb and d.total_mb>=768 then
    P.effective=P.effective=="light" and "balanced" or "high";P.good=0
  end
end
function P.update(dt,d,active,boot)
  P.frames=P.frames+1;P.elapsed=P.elapsed+math.max(0,dt or 0)
  if dt and dt>=0.25 then P.stalls=P.stalls+1 end
  if P.elapsed>=5 then
    P.fps=P.frames/P.elapsed
    if active then P.observe(d,P.fps) end
    if P.stalls>0 or (d.available_mb and d.available_mb<96) or P.logged_mode~=P.effective then
      require("lib.util").log("performance:",P.mode,P.effective,string.format("fps=%.1f",P.fps),"cpu="..tostring(d.cpu),"ram_available_mb="..tostring(d.available_mb),"rss_mb="..tostring(d.rss_mb),"stalls="..P.stalls)
      P.logged_mode=P.effective
    end
    P.frames,P.elapsed,P.stalls=0,0,0
  end
  collectgarbage("step",boot and 32 or P.profile().gc)
end
return P
