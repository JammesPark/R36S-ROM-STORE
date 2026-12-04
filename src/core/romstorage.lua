-- Destinos de ROMs: pastas de sistemas, independentes do instalador de ports.
-- Validacao de SD1/SD2 reaproveita a deteccao existente, sem gravar em /ports.
local L = require("lib.i18n").L
local U = require("lib.util")
local Ports = require("core.portstorage")
local R = {}
local FOLDERS = {
  ["3do"]="3do", amigacd32="amigacd32", atari2600="atari2600",
  dreamcast="dreamcast", gamegear="gamegear", gb="gb", gba="gba", gbc="gbc",
  mame="mame", mastersystem="mastersystem", megadrive="megadrive", n64="n64",
  nds="nds", neogeo="neogeo", nes="nes", pcengine="pcengine", psp="psp",
  psx="psx", saturn="saturn", snes="snes",
  cps1="cps1", cps2="cps2", cps3="cps3", ["psp-minis"]="psp",
}
local ALIASES = { megadrive="genesis", mastersystem="sms", mame="mame2003" }
R.FOLDERS = FOLDERS

local function same_filesystem(a,b)
  local function dev(path)
    return (U.capture("df -Pk " .. U.shq(path) .. " 2>/dev/null | tail -n 1") or ""):match("^(%S+)")
  end
  return dev(a) and dev(a) == dev(b)
end

local function no_symlink(path)
  return not U.exec_ok("test -L " .. U.shq(path))
end

local function pref(card)
  local ok,P=pcall(require,"core.prefs")
  if not ok then return nil end
  local good,v=pcall(P.get,"rom_root_"..card)
  return good and v or nil
end
function R.choices(cached)
  return Ports.rom_candidates and Ports.rom_candidates(cached) or {}
end
function R.select(card,root)
  if card~="sd1" and card~="sd2" then return false end
  if root then
    local found=false
    for _,d in ipairs(R.choices(false)) do if d.card==card and d.root==root then found=true;break end end
    if not found then return false end
    local sd=Ports.get(card,false,true,root)
    if not sd or not sd.available then return false end
  end
  require("core.prefs").set("rom_root_"..card,root)
  R.invalidate()
  return true
end
function R.get(card, system, cached, root, ignore_pref)
  local folder = FOLDERS[system]
  if not folder then return { available=false, reason=L("Sistema de ROM não suportado"), label=card } end
  local chosen=root or (not ignore_pref and pref(card) or nil)
  local sd = Ports.get(card,cached,true,chosen)
  if not sd then return {available=false, reason=L("Cartão inválido"), label=card} end
  local result={card=card, root=sd.root, system=system, label=sd.label, free=sd.free}
  if not sd.root then result.available=false;result.reason=sd.reason;return result end
  local alias=ALIASES[system]
  if alias and U.is_dir(sd.root.."/"..alias) and not U.is_dir(sd.root.."/"..folder) then folder=alias end
  result.folder=folder
  result.path=sd.root.."/"..folder
  if not sd.available then result.reason=sd.reason; return result end
  if not no_symlink(result.root) or not no_symlink(result.path) then
    result.reason=L("O destino contém um link simbólico e não é seguro"); return result
  end
  if U.is_dir(result.path) and not same_filesystem(result.root,result.path) then
    result.reason=L("A pasta do sistema está em outro dispositivo"); return result
  end
  if U.is_dir(result.path) then
    if not U.exec_ok("test -w "..U.shq(result.path)) then
      result.reason=L("Sem permissão para gravar na pasta do sistema"); return result
    end
  elseif not U.exec_ok("test -w "..U.shq(result.root)) then
    result.reason=L("Cartão sem permissão de gravação"); return result
  end
  result.available=true
  return result
end

local read_cache={}
local function now() return love and love.timer and love.timer.getTime() or os.time() end
function R.invalidate() read_cache={};if Ports.invalidate then Ports.invalidate() end end

-- Display-only cache. All write/delete paths must use R.validate (fresh).
local function find_path(path,system,cached)
  for _,card in ipairs({"sd1","sd2"}) do
    local d=R.get(card,system,cached)
    if d.path==path then return d end
  end
  -- Previously installed ROMs remain manageable after changing the preference.
  local root=path:match("^(.*)/[^/]+$")
  for _,choice in ipairs(R.choices(cached)) do
    if choice.root==root then
      local d=R.get(choice.card,system,cached,root,true)
      if d.path==path then return d end
    end
  end
end
function R.validate_cached(path,system)
  if type(path)~="string" or not FOLDERS[system] then return false end
  local key=system.."|"..path
  local t=now();local hit=read_cache[key]
  if hit and t-hit.t<10 then return hit.ok,hit.details end
  local d=find_path(path,system,true)
  local valid=d and d.available==true or false
  read_cache[key]={t=t,ok=valid,details=d}
  return valid,d
end

function R.validate(path, system)
  if type(path)~="string" or not FOLDERS[system] then return false,L("Sistema de ROM inválido") end
  local d=find_path(path,system,false)
  if d and d.available then return true,d end
  return false,d and (d.label..": "..(d.reason or L("indisponível"))) or L("Destino de ROM inválido para este sistema")
end

function R.tmp_dir(path, system)
  local ok, d = R.validate(path, system)
  return ok and (d.root.."/.r36sromsstore_tmp") or nil
end

-- Nao confiar na extensao de uma URL remota para escolher o sistema.
-- Ela serve somente para recuperar o nome original do arquivo.
function R.filename(p)
  local url=tostring(p.download_url or "")
  local filename=(url:match("([^/]+)$") or ""):gsub("[?#].*$", "")
  filename=filename:gsub("%%(%x%x)",function(h) return string.char(tonumber(h,16)) end)
  filename=filename:gsub("[/%\\%c]", "_"):gsub("^%s+", ""):gsub("%s+$", "")
  if filename=="" or filename=="." or filename==".." or #filename>200 then return nil end
  return filename
end

return R
