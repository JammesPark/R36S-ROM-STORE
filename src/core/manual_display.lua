-- Adapted from R36S PORT HUB 0.5.5, Lag do Lira, GPL-3.0.
-- Keep the existing physical-panel compensation; only negotiate SDL modes.
local M={}
local function dimensions(w,h)
  return type(w)=="number" and type(h)=="number" and w>=240 and h>=160 and w<=8192 and h<=8192
end
function M.list(window)
  local result,seen={},{}
  local ok,w,h,flags=pcall(window.getMode)
  local display=ok and flags and flags.display or 1
  local function add(x,y)
    if dimensions(x,y) then
      local key=x.."x"..y
      if not seen[key] then seen[key]=true;result[#result+1]={w=x,h=y,label=key} end
    end
  end
  local good,modes=pcall(window.getFullscreenModes,display)
  if good and type(modes)=="table" then for _,m in ipairs(modes) do add(m.width,m.height) end end
  if ok then add(w,h) end
  table.sort(result,function(a,b) return a.w==b.w and a.h<b.h or a.w<b.w end)
  return result
end
function M.restore(window,old)
  if not old then return false end
  local ok,res=pcall(window.setMode,old.w,old.h,old.flags)
  if ok and res then return true end
  -- SDL desktop fallback if exclusive restore fails.
  ok,res=pcall(window.setMode,0,0,{fullscreen=true,fullscreentype="desktop",display=old.flags.display or 1,vsync=1})
  return ok and res==true
end
function M.try(window,w,h)
  local supported=false
  for _,m in ipairs(M.list(window)) do if m.w==w and m.h==h then supported=true;break end end
  if not supported then return nil,"unsupported" end
  local ok,cw,ch,flags=pcall(window.getMode)
  if not ok or not dimensions(cw,ch) or type(flags)~="table" then return nil,"current" end
  local old={w=cw,h=ch,flags=flags}
  local nextflags={}
  for k,v in pairs(flags) do nextflags[k]=v end
  if flags.fullscreen then nextflags.fullscreentype="exclusive" end
  local good,res=pcall(window.setMode,w,h,nextflags)
  local read,x,y=pcall(window.getMode)
  if not good or not res or not read or x~=w or y~=h then
    M.restore(window,old)
    return nil,"rejected"
  end
  return old
end
return M
