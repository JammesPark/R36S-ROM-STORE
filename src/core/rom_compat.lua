-- Conservative device policy: no hardware inference from firmware branding.
local U=require("lib.util")
local L=require("lib.i18n").L
local M={}
local aliases={["psp-minis"]="psp",genesis="megadrive",sms="mastersystem",mame2003="mame",neocd="neogeocd",sgfx="supergrafx",fbneo="fbneo"}
local function canonical(s) s=tostring(s or ""):lower();return aliases[s] or s end
local function set(s) local t={} for k in s:gmatch("%S+") do t[k]=true end return t end
local partial=set("psp n64 nds dreamcast saturn 3do amigacd32")
local blocked=set("ps2 gamecube gc wii wiiu switch ps3 ps4 xbox xbox360 3ds vita psvita")
local baseline=set("gb gbc gba nes snes megadrive mastersystem gamegear atari2600 pcengine psx neogeo cps1 cps2 cps3 mame")
M.labels={}
M.filters={}
function M.relocalize()
  M.labels.compatible=L("Compatível")
  M.labels.experimental=L("Parcial")
  M.labels.incompatible=L("Incompatível")
  M.labels.unverified=L("Não identificado")
  M.filters.compatible=L("Compatíveis")
  M.filters.recommended=L("Compatíveis e parciais")
  M.filters.all=L("Todos os sistemas")
  -- Cached reasons are localized; keep hardware detection but rebuild the reasons.
  M.cache={}
end
M.relocalize()
function M.classify(id,e)
  id=canonical(id);e=e or {}
  local soc=tostring(e.soc or ""):lower()
  local known=soc=="rk3326"
  local configured=e.systems and e.systems[id]
  if known and blocked[id] then return "incompatible",L("O hardware RK3326 não possui capacidade prática para este sistema.") end
  if configured then
    if known and partial[id] then return "experimental",L("Desempenho variável conforme o jogo e o emulador.") end
    if configured.verified and (not known or baseline[id]) then return "compatible",L("Emulador ou core localizado; desempenho por jogo não garantido.") end
    return "experimental",L("Sistema configurado; disponibilidade do emulador não confirmada.")
  end
  if known and partial[id] then return "experimental",L("Desempenho limitado; emulador não confirmado.") end
  return "unverified",L("Não foi possível confirmar o emulador deste sistema.")
end
function M.detect(force)
  if M.env and not force then return M.env end
  local ok,env=pcall(function() return require("core.compat").detect(force) end)
  env=ok and type(env)=="table" and env or {}
  env.runtime_list=env.runtime_list or {}
  local systems,checks={},{}
  local config_source
  local home=os.getenv("HOME") or "/home/ark"
  local paths={os.getenv("R36SBR_ES_SYSTEMS") or "", "/storage/.config/emulationstation/es_systems.cfg", "/storage/.emulationstation/es_systems.cfg", "/userdata/system/configs/emulationstation/es_systems.cfg", home.."/.emulationstation/es_systems.cfg", "/etc/emulationstation/es_systems.cfg"}
  for _,path in ipairs(paths) do
    local s=path~="" and U.read_file(path)
    if s and #s<4194304 then
      s=s:gsub("<!%-%-.-%-%->","")
      for block in s:gmatch("<system>(.-)</system>") do
        local name=block:match("<name>%s*(.-)%s*</name>")
        local command=block:match("<command>%s*(.-)%s*</command>")
        if name and command then
          local exe=command:match("^%s*([/%w_.%-]+)")
          local id=canonical(name)
          systems[id]={verified=false,executable=exe}
          -- Only test paths; never execute ES commands. Generic launchers do not prove cores.
          if exe and exe:match("^/") and not exe:find("retroarch") and not exe:find("launch") and not exe:find("emulator") and not exe:match("/sh$") and not exe:match("/bash$") then
            checks[#checks+1]="if test -x "..U.shq(exe).."; then printf '%s\\n' "..U.shq(id).."; fi"
          end
          local core=command:match("%-L%s+([/%w_.%-]+%.so)")
          if core and core:sub(1,1)=="/" then systems[id].core=core; checks[#checks+1]="if test -f "..U.shq(core).."; then printf '%s\\n' "..U.shq(id).."; fi" end
        end
      end
      if next(systems) then config_source=path;break end
    end
  end
  if #checks>0 then
    local verified=U.capture(table.concat(checks,"; ")) or ""
    for id in verified:gmatch("[^\n]+") do if systems[id] then systems[id].verified=true end end
  end
  env.systems=systems;env.rom_config_source=config_source;M.env=env;M.cache={};return env
end
function M.evaluate(id)
  local key=canonical(id)
  if M.cache and M.cache[key] then return M.cache[key] end
  local env=M.detect()
  if not M.cache[key] then
    local status,reason=M.classify(key,env)
    M.cache[key]={status=status,reason=reason}
  end
  return M.cache[key]
end
function M.mode()
  local p=require("core.prefs").get("rom_compat_filter")
  return M.filters[p] and p or "recommended"
end
function M.cycle()
  local nextmode=({recommended="all",all="compatible",compatible="recommended"})[M.mode()]
  require("core.prefs").set("rom_compat_filter",nextmode)
  return nextmode
end
function M.visible(id,mode)
  mode=mode or M.mode()
  local status=M.evaluate(id).status
  if mode=="all" then return true end
  if mode=="compatible" then return status=="compatible" end
  -- Unknown devices must not lose their catalog.
  if status=="unverified" then return true end
  return status~="incompatible"
end
function M.evidence(id)
  return M.detect().systems[canonical(id)]
end
function M.allowed(id)
  local r=M.evaluate(id)
  return r.status~="incompatible",r.reason
end
return M
