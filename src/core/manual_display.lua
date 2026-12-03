-- Adapted from R36S PORT HUB 0.5.5, Lag do Lira, GPL-3.0.
-- Keep the existing physical-panel compensation. Present the upstream common
-- resolutions even when KMSDRM/SDL exposes only its current display mode.
local M={}
-- Common handheld modes from R36S PORT HUB 0.5.5 (GPL-3.0).
M.COMMON={{480,320},{640,480},{720,480},{720,720},{854,480},{960,544},{960,640},{1024,600},{1024,768},{1280,720},{1280,800},{1920,1080}}
local function dimensions(w,h)
  return type(w)=="number" and type(h)=="number" and w>=240 and h>=160 and w<=8192 and h<=8192
end
function M.parse(s)
  local w,h=tostring(s or ""):match("^(%d+)x(%d+)$")
  w,h=tonumber(w),tonumber(h)
  if dimensions(w,h) then return w,h end
end
M.KNOWN = {
  { "rg52mini", "AISLPC RG52 Mini", 1280, 720 },
  { "rgcubexx", "Anbernic RG CubeXX", 720, 720 }, { "rgcube", "Anbernic RG Cube", 720, 720 },
  { "rg34xx", "Anbernic RG34XX", 720, 480 }, { "rg28xx", "Anbernic RG28XX", 640, 480 },
  { "rg35xx", "Anbernic RG35XX", 640, 480 }, { "rg40xxv", "Anbernic RG40XX V", 640, 480 },
  { "rg40xx", "Anbernic RG40XX", 640, 480 }, { "rg353", "Anbernic RG353", 640, 480 },
  { "rg503", "Anbernic RG503", 960, 544 }, { "rg351mp", "Anbernic RG351MP", 640, 480 },
  { "rg351v", "Anbernic RG351V", 640, 480 }, { "rg351", "Anbernic RG351P/M", 480, 320 },
  { "rg552", "Anbernic RG552", 1920, 1152 },
  { "rgb10max3", "Powkiddy RGB10 Max 3", 1280, 720 }, { "rgb10max2", "Powkiddy RGB10 Max 2", 854, 480 },
  { "rgb20sx", "Powkiddy RGB20SX", 720, 720 }, { "rgb20pro", "Powkiddy RGB20 Pro", 1024, 768 },
  { "rgb20s", "Powkiddy RGB20S", 640, 480 }, { "rgb30", "Powkiddy RGB30", 720, 720 },
  { "rk2023", "Powkiddy RK2023", 640, 480 }, { "x55", "Powkiddy X55", 1280, 720 },
  { "r36hpromax", "R36H ProMax", 1024, 768 }, { "r36max2", "R36 Max 2", 1024, 768 },
  { "r36max", "R36 Max", 720, 720 }, { "r36ultrax", "R36 Ultra X", 1024, 768 },
  { "r36ultra", "R36 Ultra", 720, 720 }, { "r36h", "R36H", 640, 480 }, { "r36splus", "R36S Plus", 720, 720 }, { "r36s", "R36S", 640, 480 },
  { "tg5040", "TrimUI Smart Pro", 1280, 720 }, { "tg3040", "TrimUI Brick", 1024, 768 },
  { "odroidgo3", "ODROID-GO Super", 854, 480 }, { "odroidgo2", "ODROID-GO Advance", 480, 320 },
}

local function read_dt(name)
  for _, base in ipairs({ "/proc/device-tree/", "/sys/firmware/devicetree/base/" }) do
    local f=io.open(base..name,"rb");local s=f and f:read(4096);if f then f:close() end
    if s and s ~= "" then return (s:gsub("%z", " "):gsub("%s+$", "")) end
  end
end

--- reconhece o console pelo nome no Device Tree: primeiro na base de placas
--- do hub (nome exato), depois pela lista de consoles conhecidos
function M.identify(model_override)
  M.device = nil
  local model = model_override or read_dt("model")
  if not model or model == "" then return nil end
  local okj, json = pcall(require, "lib.json")
  local okr, raw = false,nil
  if love and love.filesystem and love.filesystem.read then okr,raw=pcall(love.filesystem.read,"data/console_signatures.json") end
  local db = okj and okr and raw and json.decode(raw) or nil
  for _, b in ipairs(db and db.boards or {}) do
    if b.match and b.match.model == model and b.resolution then
      local w, h = M.parse(b.resolution)
      if w then
        if h > w then w, h = h, w end   -- painel em pe: o sistema gira a imagem
        M.device = { name = b.name, model = model, w = w, h = h }
        return M.device
      end
    end
  end
  local key = model:lower():gsub("[%s%-_]", "")
  local compat = (read_dt("compatible") or ""):lower():gsub("[%s%-_]", "")
  for _, k in ipairs(M.KNOWN) do
    if key:find(k[1], 1, true) or compat:find(k[1], 1, true) then
      M.device = { name = k[2], model = model, w = k[3], h = k[4] }
      return M.device
    end
  end
  M.device = { model = model }   -- nome lido, mas tela desconhecida
  return M.device
end

-- Lira's mode check uses the graphics surface, rather than window metadata.
function M.current(window,graphics)
  graphics=graphics or (love and love.graphics)
  if graphics and graphics.getDimensions then
    local ok,w,h=pcall(graphics.getDimensions)
    if ok and dimensions(w,h) then return w,h end
    return nil
  end
  local ok,w,h=pcall(window.getMode)
  if ok and dimensions(w,h) then return w,h end
end
local function log(...)
  local ok,U=pcall(require,"lib.util")
  if ok and U.log then U.log(...) end
end
local function snapshot(window)
  local ok,w,h,flags=pcall(window.getMode)
  if not ok or not dimensions(w,h) or type(flags)~="table" then return nil end
  local gw,gh=M.current(window)
  return {w=w,h=h,flags=flags,gw=gw,gh=gh}
end
function M.list(window)
  local result,seen={},{}
  local ok,w,h,flags=pcall(window.getMode)
  local display=ok and flags and flags.display or 1
  local function add(x,y,source)
    if dimensions(x,y) then
      local key=x.."x"..y
      local item=seen[key]
      if not item then
        item={w=x,h=y,label=key};seen[key]=item;result[#result+1]=item
      end
      if source then item[source]=true end
    end
  end
  for _,m in ipairs(M.COMMON) do add(m[1],m[2],"common") end
  local good,modes=pcall(window.getFullscreenModes,display)
  if good and type(modes)=="table" then for _,m in ipairs(modes) do add(m.width,m.height,"reported") end end
  if ok then add(w,h,"reported") end
  local gw,gh=M.current(window);add(gw,gh,"reported")
  local desk,x,y=pcall(window.getDesktopDimensions,display)
  if desk then add(x,y,"reported") end
  local D=require("core.display")
  if D.detected then
    local measured=D.physical_source and D.physical_source:match("^/sys/")
    add(D.physical_w,D.physical_h,measured and "physical" or "reported")
  end
  local dv=M.device
  if dv and dv.w then add(dv.w,dv.h,"device") end
  table.sort(result,function(a,b) local aa,bb=a.w*a.h,b.w*b.h;return aa==bb and a.w<b.w or aa<bb end)
  return result
end
-- Apply fresh flags as in Lira 0.5.5; do not copy stale desktop/fullscreen,
-- high-DPI or minimum-size flags from getMode into a new exclusive mode.
local function flags(window,automatic)
  local ok,_,_,old=pcall(window.getMode)
  return {fullscreen=not os.getenv("R36SBR_WINDOWED"),fullscreentype=automatic and "desktop" or "exclusive",
    vsync=1,display=ok and type(old)=="table" and old.display or 1}
end
local function apply(window,w,h,f)
  local ok,res=pcall(window.setMode,w,h,f)
  local gw,gh=M.current(window)
  log("video: solicitado",w,h,"grafico obtido",gw,gh,"SDL",ok,tostring(res),f.fullscreentype)
  return ok and res==true,gw,gh
end
function M.restore(window,old)
  if not old then return false end
  local ok,x,y=apply(window,old.w,old.h,old.flags)
  if ok and x==(old.gw or old.w) and y==(old.gh or old.h) then return true end
  if os.getenv("R36SBR_WINDOWED") then return (apply(window,640,480,flags(window,true))) end
  return (apply(window,0,0,flags(window,true)))
end
function M.auto(window)
  local old=snapshot(window)
  if not old then return nil,"current" end
  local w,h=0,0
  if os.getenv("R36SBR_WINDOWED") then w,h=640,480 end
  local ok,gw,gh=apply(window,w,h,flags(window,true))
  if ok and gw and gh then return old end
  M.restore(window,old)
  return nil,"rejected"
end
function M.try(window,w,h)
  local supported=false
  for _,m in ipairs(M.list(window)) do if m.w==w and m.h==h then supported=true;break end end
  if not supported then return nil,"unsupported" end
  local old=snapshot(window)
  if not old then return nil,"current" end
  -- A mode already in use should not blank the screen needlessly.
  if old.gw==w and old.gh==h then return old end
  local good,x,y=apply(window,w,h,flags(window,false))
  if not good or x~=w or y~=h then
    M.restore(window,old)
    return nil,"rejected",x,y
  end
  return old
end
-- Read-back prevents unsafe testing when settings cannot be persisted.
function M.persist(key,value)
  local P=require("core.prefs")
  P.set(key,value)
  local ok,raw=pcall(love.filesystem.read,"settings.txt")
  if not ok or type(raw)~="string" then return false end
  local actual
  for line in raw:gmatch("[^\r\n]+") do
    local k,v=line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    if k==key then actual=v end
  end
  return actual==value
end
return M
