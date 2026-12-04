-- Escolha de destino dos ports. Nao confunde /roms2 com um segundo SD
-- quando a pasta existe mas esta no mesmo sistema de arquivos de /roms.
local L = require("lib.i18n").L
local C = require("config")
local U = require("lib.util")
local S = {}


local function fsinfo(root)
  if not U.is_dir(root) then return nil end
  local txt = U.capture("df -Pk " .. U.shq(root) .. " 2>/dev/null | tail -n 1") or ""
  local dev, total, used, free, pct, mounted = txt:match("^(%S+)%s+(%d+)%s+(%d+)%s+(%d+)%s+(%S+)%s+(%S+)")
  if not dev then return nil end
  local real = U.trim(U.capture("readlink -f " .. U.shq(root) .. " 2>/dev/null") or "")
  return { device = dev, free = tonumber(free) * 1024, real = real, mount = mounted }
end

local snapshot, snapshot_at, candidates_snapshot
local function now() return love and love.timer and love.timer.getTime() or os.time() end
function S.invalidate() snapshot=nil;snapshot_at=nil;candidates_snapshot=nil end
function S.roots(cached)
  if cached and snapshot and now()-snapshot_at<10 then return snapshot end
  local roots,seen,choices={}, {}, {}
  local osinfo=fsinfo("/")
  if not osinfo then return roots end
  local candidates={"/roms","/storage/roms","/userdata/roms","/roms2","/storage/roms2","/run/archr/roms2","/run/archr/card2","/mnt/mmc/ROMS","/mnt/sdcard/ROMS","/mnt/union/ROMS","/mnt/SDCARD/Roms","/storage/games-external/roms","/storage/games-internal/roms","/mnt/SDCARD/roms"}
  local cfgs={os.getenv("R36SBR_ES_SYSTEMS") or "", "/storage/.config/emulationstation/es_systems.cfg", "/storage/.emulationstation/es_systems.cfg", "/userdata/system/configs/emulationstation/es_systems.cfg", (os.getenv("HOME") or "/home/ark").."/.emulationstation/es_systems.cfg", "/etc/emulationstation/es_systems.cfg"}
  local preferred={}
  for _,cfg in ipairs(cfgs) do
    local s=cfg~="" and U.read_file(cfg)
    if s and #s<4194304 then
      s=s:gsub("<!%-%-.-%-%->","")
      for block in s:gmatch("<system>(.-)</system>") do
        local name=block:match("<name>%s*(.-)%s*</name>")
        local path=block:match("<path>%s*(.-)%s*</path>")
        if name and name~="ports" and path then
          local root=path:gsub("/+$",""):match("^(.*)/[%w_%-]+$")
          if root and root:sub(1,1)=="/" and root~="" and not root:find("%.%.",1,false) and not root:find("[%c\\]") then preferred[#preferred+1]=root end
        end
      end
      if #preferred>0 then break end
    end
  end
  local launcher=(C.PORTS_DIR or ""):match("^(.*)/ports/?$")
  if launcher then preferred[#preferred+1]=launcher end
  for _,v in ipairs(candidates) do preferred[#preferred+1]=v end
  local checked={}
  for _,v in ipairs(preferred) do
    local info
    if not checked[v] then checked[v]=true;info=fsinfo(v) end
    if info and info.real~="" and info.real~="/" and info.device~=osinfo.device and info.mount~="/" then
      local card=(v:match("roms2$") or info.real:match("roms2$") or v=="/mnt/sdcard/ROMS" or v=="/run/archr/card2" or v:find("/games-external/",1,true) or info.real:find("/games-external/",1,true)) and "sd2" or "sd1"
      local duplicate=false
      for _,d in ipairs(choices) do if d.root==info.real then duplicate=true;break end end
      if not duplicate then choices[#choices+1]={root=info.real,card=card,device=info.device,free=info.free} end
      if not roots[card] and not seen[info.device] then roots[card]=info.real;seen[info.device]=true end
    end
  end
  snapshot,snapshot_at,candidates_snapshot=roots,now(),choices
  return roots
end
function S.rom_candidates(cached)
  S.roots(cached)
  return candidates_snapshot or {}
end
function S.get(card,cached,rom_only,selected_root)
  if card~="sd1" and card~="sd2" then return nil end
  local ROOTS=S.roots(cached)
  local root=ROOTS[card]
  if rom_only and selected_root then
    root=nil
    for _,d in ipairs(candidates_snapshot or {}) do if d.root==selected_root and d.card==card then root=d.root;break end end
  end
  if not root then return {card=card,label=card=="sd1" and "SD1" or "SD2",available=false,reason=L("cartão não encontrado")} end
  local path = root .. "/ports"
  local data = { card = card, root = root, path = path, label = card == "sd1" and "SD1" or "SD2" }
  local info=fsinfo(root)
  local primary=card=="sd2" and ROOTS.sd1 and fsinfo(ROOTS.sd1) or nil
  if rom_only and selected_root then
    local chosen_primary=ROOTS.sd1
    local ok,P=pcall(require,"core.prefs")
    if ok then
      local good,saved=pcall(P.get,"rom_root_sd1")
      if good and saved then
        for _,d in ipairs(candidates_snapshot or {}) do if d.card=="sd1" and d.root==saved then chosen_primary=saved;break end end
      end
    end
    primary=card=="sd2" and chosen_primary and fsinfo(chosen_primary) or nil
  end
  local path_info = not rom_only and U.is_dir(path) and fsinfo(path) or nil
  local separate = card ~= "sd2" or (info and (not primary or info.device ~= primary.device)
    and info.mount ~= "/" and (not primary or info.real == "" or info.real ~= primary.real))
  data.readable = (info and separate and path_info and path_info.device == info.device) and true or false
  local osinfo=fsinfo("/")
  if not info or not osinfo or info.device==osinfo.device or info.mount=="/" then
    data.reason = L("cartão não encontrado")
  elseif card == "sd2" and ((primary and info.device == primary.device) or info.mount == "/"
      or (primary and info.real ~= "" and info.real == primary.real)) then
    data.reason = L("segundo cartão não montado separadamente")
  elseif rom_only then
    data.available=true;data.free=info.free;data.readable=true
  elseif path_info and path_info.device ~= info.device then
    data.reason = L("a pasta ports aponta para outro cartão")
  elseif path_info and not U.exec_ok("test -w " .. U.shq(path)) then
    data.reason = L("pasta de ports sem permissão de gravação")
  elseif not path_info and not U.exec_ok("test -w " .. U.shq(root)) then
    data.reason = L("cartão sem permissão de gravação")
  else
    data.available = true
    data.free = info.free
  end
  return data
end

function S.from_path(path)
  for _,card in ipairs({"sd1","sd2"}) do local d=S.get(card);if d.path==path and path then return d end end
  return nil
end

function S.validate(path)
  local d = S.from_path(path)
  if not d then return false, L("Destino inválido: escolha SD1 ou SD2.") end
  if not d.available then return false, d.label .. ": " .. (d.reason or L("indisponível")) end
  return true, d
end

-- Arquivos temporarios ficam no MESMO cartao selecionado. Assim mover os
-- arquivos extraidos nao depende de copiar dados entre cartoes.
function S.tmp_dir(path)
  local d = S.from_path(path)
  return d and (d.root .. "/.r36sromsstore_tmp") or C.TMP_DIR
end

return S
